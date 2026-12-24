
import models.io.crossplane.helmm.v1alpha1 as helmv1alpha1
import models.io.crossplane.helmm.v1beta1 as helmv1beta1
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1
import models.io.upbound.platform.gitops.v1alpha1 as gitopsv1alpha1
import models.k8s.apimachinery.pkg.apis.meta.v1 as metav1


_items = [
    metav1alpha1.E2ETest{
        metadata.name: "flux-e2e-test"
        spec= {
            crossplane = {
                version = "2.5.0-up.2"
                autoUpgrade.channel = "Rapid"
            }
            defaultConditions: ["Ready"]
            manifests: [
                {
                    apiVersion: "aws.platform.upbound.io/v1alpha1"
                    kind: "EKS"
                    metadata.name: "configuration-gitops-flux-cluster"
                    metadata.namespace: "default"
                    spec = {
                        parameters = {
                            accessConfig = {
                                authenticationMode = "API_AND_CONFIG_MAP"
                                bootstrapClusterCreatorAdminPermissions = True
                            }
                            id = "uptest-gitops-flux-cluster"
                            nodes = {
                                count = 1
                                instanceType = "t3.small"
                            }
                            region = "us-west-1"
                            version = "1.33"
                        }
                    }
                }
                gitopsv1alpha1.Flux {
                    metadata = {
                        name = "test-flux-instance"
                        namespace = "default"
                    }
                    spec = {
                        parameters = {
                            providerConfigName = "uptest-gitops-flux-cluster"
                            managementPolicies = ["*"]
                            operators = {
                                flux = { version = "2.16.4" }
                                fluxSync = { version = "1.13.4" }
                            }
                            source = {
                                git = {
                                    # Plain Kubernetes objects: the EKS cluster has no
                                    # Crossplane, and sync-flux waits for the Kustomization
                                    # to become Ready, so this proves Flux syncs.
                                    url = "https://github.com/upbound/configuration-gitops-flux"
                                    ref = { name = "refs/heads/main" }
                                    interval = "5m0s"
                                    timeout = "60s"
                                    path = "./tests/fixtures/flux-sync"
                                }
                            }
                        }
                    }
                }
            ]
            initResources: [
                {
                    apiVersion: "pkg.crossplane.io/v1"
                    kind: "Configuration"
                    metadata.name: "configuration-aws-eks"
                    spec.package: "xpkg.upbound.io/upbound/configuration-aws-eks:v2.4.0"
                }
                {
                    apiVersion: "pkg.crossplane.io/v1"
                    kind: "Configuration"
                    metadata.name: "configuration-aws-network"
                    spec.package: "xpkg.upbound.io/upbound/configuration-aws-network:v2.2.0"
                }
                {
                    apiVersion: "pkg.crossplane.io/v1"
                    kind: "Provider"
                    metadata.name: "upbound-provider-family-aws"
                    spec.package: "xpkg.upbound.io/upbound/provider-family-aws:v2.10.0"
                }
            ]
            extraResources: [
                {
                    apiVersion: "aws.m.upbound.io/v1beta1"
                    kind: "ProviderConfig"
                    metadata = {
                        name = "default"
                        namespace = "default"
                    }
                    spec.credentials = {
                        source = "Upbound"
                        upbound = {
                            webIdentity = {
                                roleARN = "arn:aws:iam::609897127049:role/solutions-e2e-provider-aws"
                            }
                        }
                    }
                }
                # Not a manifest: up deletes manifests all at once, and in-cluster
                # controllers (public subnets) lose the AWS APIs with the network's
                # routes before they delete their volumes and load balancers. The
                # workflow deletes extraResources after everything else.
                {
                    apiVersion: "aws.platform.upbound.io/v1alpha1"
                    kind: "Network"
                    metadata.name: "configuration-gitops-flux-network"
                    metadata.namespace: "default"
                    spec.parameters = {
                        id: "uptest-gitops-flux-cluster"
                        region: "us-west-1"
                        vpcCidrBlock: "192.168.0.0/16"
                        subnets: [
                            {
                                availabilityZone: "us-west-1b"
                                type: "public"
                                cidrBlock: "192.168.0.0/18"
                            }
                            {
                                availabilityZone: "us-west-1c"
                                type: "public"
                                cidrBlock: "192.168.64.0/18"
                            }
                            {
                                availabilityZone: "us-west-1b"
                                type: "private"
                                cidrBlock: "192.168.128.0/18"
                            }
                            {
                                availabilityZone: "us-west-1c"
                                type: "private"
                                cidrBlock: "192.168.192.0/18"
                            }
                        ]
                    }
                }
            ]
            skipDelete: False
            timeoutSeconds: 4500
        }
    }
]
items= _items
