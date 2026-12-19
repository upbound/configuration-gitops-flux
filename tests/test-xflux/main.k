
import models.io.crossplane.helmm.v1beta1 as helmv1beta1
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1
import models.k8s.apimachinery.pkg.apis.meta.v1 as metav1

_spec = {
    compositionPath: "apis/flux/composition.yaml"
    xrPath: "examples/flux-xr.yaml"
    xrdPath: "apis/flux/definition.yaml"
    timeoutSeconds: 120
    validate: False
}

_releaseFlux = helmv1beta1.Release {
    metadata = {
        name = "release-flux"
    }
    spec = {
        providerConfigRef = {
            kind = "ProviderConfig"
            name = "configuration-gitops-flux"
        }
        managementPolicies = ["*"]
        forProvider = {
            chart = {
                name = "flux2"
                version = "2.10.6"
                url = "https://github.com/fluxcd-community/helm-charts/releases/download/flux2-2.10.6/flux2-2.10.6.tgz"
            }
            namespace = "flux-system"
            values = {
                imageAutomationController = { create = False }
                imageReflectionController = { create = False }
            }
        }
    }
}

_syncFlux = helmv1beta1.Release {
    metadata = {
        name = "sync-flux"
    }
    spec = {
        providerConfigRef = {
            kind = "ProviderConfig"
            name = "configuration-gitops-flux"
        }
        managementPolicies = ["*"]
        forProvider = {
            chart = {
                name = "flux2-sync"
                version = "1.7.2"
                repository = "https://fluxcd-community.github.io/helm-charts"
            }
            namespace = "flux-system"
            values = {
                gitRepository = {
                    spec = {
                        # GitRepository v1 has no gitImplementation field.
                        "(gitImplementation == `null`)" = True
                        timeout = "60s"
                        interval = "5m0s"
                        url = "https://github.com/upbound/platform-ref-aws/"
                        ref = {
                            name = "refs/heads/main"
                            branch = ""
                        }
                    }
                }
                kustomization = {
                    spec = {
                        sourceRef = { kind = "GitRepository" }
                        interval = "5m0s"
                        path = "/"
                    }
                }
            }
        }
    }
}

_observed = lambda name: str, ready: str -> any {
    helmv1beta1.Release {
        metadata = {
            name = name
            namespace = "default"
            annotations = { "crossplane.io/composition-resource-name" = name }
        }
        spec.forProvider.chart.name = name
        status.conditions = [
            { type = "Ready", status = ready, reason = "Available" if ready == "True" else "Creating", lastTransitionTime = "2025-01-01T00:00:00Z" }
            { type = "Synced", status = "True", reason = "ReconcileSuccess", lastTransitionTime = "2025-01-01T00:00:00Z" }
        ]
    }
}

_items = [
    # release-flux is rendered right away (sync-flux waits for it).
    metav1alpha1.CompositionTest{
        metadata.name: "flux-test"
        spec= _spec | {
            assertResources: [_releaseFlux]
        }
    }
    # sync-flux's GitRepository / Kustomization need release-flux's CRDs, so
    # it is rendered once release-flux is Ready.
    metav1alpha1.CompositionTest{
        metadata.name: "flux-sync-after-release-ready"
        spec= _spec | {
            observedResources: [_observed("release-flux", "True")]
            assertResources: [_releaseFlux, _syncFlux]
        }
    }
    # Once created, sync-flux stays even if release-flux turns unready
    # (e.g. during an upgrade).
    metav1alpha1.CompositionTest{
        metadata.name: "flux-sync-kept-when-release-unready"
        spec= _spec | {
            observedResources: [
                _observed("release-flux", "False")
                _observed("sync-flux", "True")
            ]
            assertResources: [_releaseFlux, _syncFlux]
        }
    }
    # Deletion order: release-flux (controllers, CRDs) is kept until sync-flux
    # is uninstalled.
    metav1alpha1.CompositionTest{
        metadata.name: "flux-deletion-order-usage"
        spec= _spec | {
            observedResources: [
                _observed("release-flux", "True")
                _observed("sync-flux", "True")
            ]
            assertResources: [
                {
                    apiVersion = "protection.crossplane.io/v1beta1"
                    kind = "Usage"
                    metadata.annotations = {
                        "crossplane.io/composition-resource-name" = "usage-release-flux-by-sync-flux"
                    }
                    spec = {
                        replayDeletion = True
                        reason = "release-flux (Flux controllers and CRDs) must stay until sync-flux is uninstalled"
                        "of" = {
                            apiVersion = "helm.m.crossplane.io/v1beta1"
                            kind = "Release"
                            resourceRef = {name = "release-flux"}
                        }
                        "by" = {
                            apiVersion = "helm.m.crossplane.io/v1beta1"
                            kind = "Release"
                            resourceRef = {name = "sync-flux"}
                        }
                    }
                }
            ]
        }
    }
]
items= _items
