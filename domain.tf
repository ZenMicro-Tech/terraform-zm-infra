### Azure DNS Configuration for Container App ###

# Create a data source for the Azure DNS zone
data "azurerm_dns_zone" "zm_dns_zone" {
  name                = "zenmicro.tech"
  resource_group_name = "zenmicro-dns"
}

# Local variables
locals {
  domain_name = "${var.domain_prefix}.zenmicro.tech"
  environment_domain = replace(azurerm_container_app.app.latest_revision_fqdn, split(".", azurerm_container_app.app.latest_revision_fqdn)[0], azurerm_container_app.app.name)
  cname_fqdn = replace(azurerm_dns_cname_record.app_cname.fqdn, "/.$/", "")
}

# Create the main CNAME record pointing to the Container App domain
resource "azurerm_dns_cname_record" "app_cname" {
  name                = var.domain_prefix
  zone_name           = data.azurerm_dns_zone.zm_dns_zone.name
  resource_group_name = "zenmicro-dns"
  ttl                 = 300
  record              = local.environment_domain
}

# Add a TXT record for domain verification - this is required for custom domain validation
# The verification code comes from the Container App, not the custom domain resource
resource "azurerm_dns_txt_record" "app_domain_verification" {
  name                = "asuid.${var.domain_prefix}"
  zone_name           = data.azurerm_dns_zone.zm_dns_zone.name
  resource_group_name = "zenmicro-dns"
  ttl                 = 300
  
  record {
    value = azurerm_container_app.app.custom_domain_verification_id
  }
}

# Create a custom domain record for the container app
resource "azurerm_container_app_custom_domain" "app_domain" {
  name                    = local.domain_name
  container_app_id        = azurerm_container_app.app.id
  certificate_binding_type = "Disabled"
  
  depends_on = [
    azurerm_dns_txt_record.app_domain_verification,
    azurerm_dns_cname_record.app_cname
  ]

  lifecycle {
    ignore_changes = [ certificate_binding_type ]
  }
}