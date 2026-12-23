terraform {
  required_version = ">= 1.5"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.16" }
  }
}

# Subscription comes from ARM_SUBSCRIPTION_ID or the az CLI login
provider "azurerm" {
  features {}

  # a new subscription has none of these registered, and azurerm 5 no longer does it by default
  resource_providers_to_register = [
    "Microsoft.Compute",
    "Microsoft.ContainerRegistry",
    "Microsoft.ContainerService",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.Storage",
  ]
}

resource "azurerm_resource_group" "main" {
  name     = var.name
  location = var.location
}

# ---------- Network ----------
# 10.0.0.0/16 is left free: AKS uses it for Kubernetes services
resource "azurerm_virtual_network" "main" {
  name                = "${var.name}-vnet"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.1.0.0/16"]
}

resource "azurerm_subnet" "aks" {
  name                 = "aks"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.1.0.0/24"]
}

# ---------- ACR ----------
# Repositories (frontend, backend) are created by the first push
resource "azurerm_container_registry" "main" {
  name                = var.acr_name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Basic"
}

# ---------- AKS ----------
resource "azurerm_kubernetes_cluster" "main" {
  name                = var.name
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  dns_prefix          = var.name

  default_node_pool {
    name            = "default"
    node_count      = 2
    vm_size         = var.node_vm_size
    os_disk_size_gb = 64
    vnet_subnet_id  = azurerm_subnet.aks.id
  }

  # fixed node count: no automatic node creation
  node_provisioning_profile {
    mode = "Manual"
  }

  # pods get their own address range, so nodes are not limited to a few pods each
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
  }

  identity {
    type = "SystemAssigned"
  }
}

# nodes pull images without a password
resource "azurerm_role_assignment" "acr_pull" {
  scope                            = azurerm_container_registry.main.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

# the subnet is ours, not AKS-managed, so the cluster needs rights on it for load balancers
resource "azurerm_role_assignment" "aks_subnet" {
  scope                            = azurerm_subnet.aks.id
  role_definition_name             = "Network Contributor"
  principal_id                     = azurerm_kubernetes_cluster.main.identity[0].principal_id
  skip_service_principal_aad_check = true
}
