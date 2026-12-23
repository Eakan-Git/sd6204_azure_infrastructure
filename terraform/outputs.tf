output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "configure_kubectl" {
  value = "az aks get-credentials --resource-group ${azurerm_resource_group.main.name} --name ${azurerm_kubernetes_cluster.main.name}"
}
