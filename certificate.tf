# Create the container app hostname binding (without certificate)
resource "azapi_resource_action" "container_app_hostname" {
  type        = "Microsoft.App/containerApps@2023-05-02-preview"
  resource_id = azurerm_container_app.app.id
  method      = "PATCH"
  
  body = {
    properties = {
      configuration = {
        ingress = {
          customDomains = [
            {
              name        = local.domain_name
              bindingType = "Disabled"
            }
          ]
        }
      }
    }
  }
  
  depends_on = [
    azurerm_container_app.app,
    azurerm_dns_txt_record.app_domain_verification
  ]
}

# Create the managed certificate
resource "azapi_resource" "container_app_certificate" {
  type      = "Microsoft.App/managedEnvironments/managedCertificates@2023-05-02-preview"
  name      = local.domain_name
  location  = azurerm_resource_group.rg.location
  parent_id = azurerm_container_app_environment.env.id
  
  body = {
    properties = {
      domainControlValidation = "HTTP"
      subjectName             = local.domain_name
    }
  }
  
  depends_on = [
    azapi_resource_action.container_app_hostname
  ]
}

# Apply the custom domain with the managed certificate
resource "azapi_resource_action" "container_app_custom_domain" {
  type        = "Microsoft.App/containerApps@2023-05-02-preview"
  resource_id = azurerm_container_app.app.id
  method      = "PATCH"
  
  body = {
    properties = {
      configuration = {
        ingress = {
          customDomains = [
            {
              name          = local.domain_name
              bindingType   = "SniEnabled"
              certificateId = azapi_resource.container_app_certificate.id
            }
          ]
        }
      }
    }
  }
  
  depends_on = [
    azapi_resource.container_app_certificate
  ]
}

# # Handle clean removal of custom domain on destroy
# resource "azapi_resource_action" "container_app_remove_custom_domain" {
#   when        = "destroy"
#   type        = "Microsoft.App/containerApps@2023-05-02-preview"
#   resource_id = azurerm_container_app.app.id
#   method      = "PATCH"
  
#   body = {
#     properties = {
#       configuration = {
#         ingress = {
#           customDomains = []
#         }
#       }
#     }
#   }

#   depends_on = [
#     azapi_resource.container_app_certificate
#   ]
# }
