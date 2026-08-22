resource "azurerm_static_web_app" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location

  sku_tier = var.sku_tier
  sku_size = var.sku_size

  public_network_access_enabled      = var.public_network_access_enabled
  preview_environments_enabled       = var.preview_environments_enabled
  configuration_file_changes_enabled = var.configuration_file_changes_enabled

  app_settings = var.app_settings

  repository_url    = var.repository_url
  repository_branch = var.repository_branch
  repository_token  = var.repository_token

  dynamic "identity" {
    for_each = var.identity != null ? [var.identity] : []
    content {
      type         = identity.value.type
      identity_ids = try(identity.value.identity_ids, null)
    }
  }

  dynamic "basic_auth" {
    # Gate on a non-sensitive null check so the sensitive password never drives for_each.
    for_each = nonsensitive(var.basic_auth == null) ? toset([]) : toset(["enabled"])
    content {
      password     = var.basic_auth.password
      environments = var.basic_auth.environments
    }
  }

  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
