# ☁️ Azure **Static Web App** Terraform Module

> Create a hardened Azure Static Web App — private and Standard-tier by default — on `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform&logoColor=white)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E4.0-0078D4?logo=microsoftazure&logoColor=white)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![type](https://img.shields.io/badge/type-standalone-8957E5)](#)
[![resources](https://img.shields.io/badge/resources-1-2E7D32)](#)

## 🧩 Overview

- 🌐 Creates one **`azurerm_static_web_app`** — global static content hosting with an optional linked backend and managed functions.
- 🔒 Secure by default: **public network access is off**, preview environments are off, and the app runs on the **Standard** tier (the only tier that supports private access, managed identity, and basic authentication).
- 🪪 Optional **managed identity** (system- or user-assigned) so the app authenticates to Key Vault, Storage, or a linked backend without embedded credentials.
- 🔑 Optional **basic authentication** to gate preview/staging builds behind a password.
- 🧾 Emits the `id`, `name`, and `default_host_name`; deliberately never emits the deployment `api_key` or the `repository_token`.

> 💡 **Why it matters:** a Static Web App fronts real users. Shipping it private on the Standard tier means the exposure surface (public URL, public preview builds) is a deliberate opt-in rather than the accident of an empty call, while custom domains, linked backends, and private endpoints stay composable as sibling modules.

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

## 🗺️ Where this fits in the family

```mermaid
flowchart TD
  RG["terraform-azurerm-resource-group"]
  SWA["terraform-azurerm-static-web-app"]
  ASWA["azurerm_static_web_app"]
  CD["terraform-azurerm-static-web-app-custom-domain"]
  FAR["terraform-azurerm-static-web-app-function-app-registration"]
  PE["terraform-azurerm-private-endpoint"]
  RA["terraform-azurerm-role-assignments"]
  CI["CI/CD pipeline"]

  RG -->|"resource_group_name + location"| SWA
  SWA --> ASWA
  ASWA -->|"id"| CD
  ASWA -->|"id"| FAR
  ASWA -->|"id"| PE
  ASWA -->|"identity_principal_id"| RA
  CI -->|"deploys content via api_key (out of band)"| ASWA

  classDef this fill:#0078D4,color:#ffffff,stroke:#004578,stroke-width:2px;
  classDef key fill:#004578,color:#ffffff,stroke:#004578;
  classDef ext fill:#eef2f7,color:#1b1b1b,stroke:#94a3b8;
  class SWA this;
  class ASWA key;
  class RG,CD,FAR,PE,RA,CI ext;
```

## 🧬 What this module builds

```mermaid
flowchart LR
  I1["name / resource_group_name / location"]
  I2["sku_tier = Standard / sku_size = Standard"]
  I3["public_network_access_enabled = false (private)"]
  I4["preview_environments_enabled = false"]
  I5["identity block (optional)"]
  I6["basic_auth block (optional, sensitive)"]
  I7["app_settings / repository_* (optional)"]

  SWA["azurerm_static_web_app.this"]

  O1["id / name"]
  O2["default_host_name"]
  O3["identity_principal_id / identity_tenant_id"]

  I1 --> SWA
  I2 --> SWA
  I3 --> SWA
  I4 --> SWA
  I5 --> SWA
  I6 --> SWA
  I7 --> SWA
  SWA --> O1
  SWA --> O2
  SWA --> O3

  classDef this fill:#0078D4,color:#ffffff,stroke:#004578,stroke-width:2px;
  class SWA this;
```

**Resource inventory**

| Resource | Cardinality | Role |
|---|---|---|
| `azurerm_static_web_app.this` | 1 (keystone) | The Static Web App, with inline optional `identity` and `basic_auth` blocks. |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| Provider | `hashicorp/azurerm` `~> 4.0` |
| Provider block | **None in this module** — the caller configures `provider "azurerm" { features {} }`, auth, and subscription. |

**Schema notes that bite**

- `name`, `resource_group_name`, and `location` are **immutable** — changing any one forces replacement.
- `sku_tier` and `sku_size` must be set to the **same** value (`Free` or `Standard`). They can be changed in place; this module defaults both to `Standard`.
- **The hosting plan gates features, and the provider enforces none of it.** From Microsoft's plan comparison, the Standard plan is required for **private endpoints**, **password protection** (the `basic_auth` block), **bring-your-own-Functions**, **custom authentication registrations**, **IP range restrictions**, **custom roles assigned by a serverless function**, and the **SLA**. `sku_tier` is validated against a two-member enum and nothing else, so a Free-plan app configured with `basic_auth` plans cleanly and the feature is simply absent afterwards — a control that was configured, reviewed, and never took effect. Read the `standard_only_features_unavailable` output.
- **Managed identity is NOT on that list.** Microsoft's plan comparison names private endpoints, custom authentication, custom roles via functions, IP restrictions and the SLA as Standard-only, and says nothing about managed identity. An earlier version of this module claimed identity was Standard-tier only; that claim is not supported and has been removed rather than restated.
- **`Free` with `public_network_access_enabled = false` is NOT rejected** — not by this module and not by the provider. It is *reported*, through the `unreachable_with_no_supported_remedy` output, because what Microsoft documents is that private endpoints require Standard, not that the flag cannot be set on Free. An earlier version of this README claimed the combination was rejected; nothing ever rejected it.
- **`identity.type` accepts all THREE values on the pinned `~> 4.0` line** — `SystemAssigned`, `UserAssigned` and the combined `SystemAssigned, UserAssigned`. The provider swaps in a different helper under `!features.FivePointOh()`; the 5.0 helper drops the combined value, so a configuration using it works today and needs revisiting at that major upgrade.
- **`sku_tier` and `sku_size` are two different API fields** — `Sku.Tier` and `Sku.Name` — with identical two-member enums, so a mismatched pair is accepted. Reported through `sku_tier_and_size_disagree` rather than refused, because neither Microsoft nor the provider publishes what a mismatch does.
- **`sku_tier` is not force-new.** Microsoft documents moving between plans in place, both directions.
- **`name` is constrained offline** to `^[0-9a-zA-Z-]{1,60}$` — letters, digits and hyphens only, so underscores and dots are refused at `terraform validate`.
- **The `basic_auth` password carries five schema rules** — eight characters, a lower-case letter, an upper-case letter, a digit, and a symbol from a **fixed set** (`! @ # $ % ^ & * ( ) , . ? " : { } | < >`). A hyphen or underscore does *not* count, which is how a generated passphrase fails.
- **`repository_url`, `repository_token` and `repository_branch` are mutually `RequiredWith`** — all three or none. That pairing is invisible in the binary provider schema.
- The computed `api_key` is a **secret** used by pipelines to publish content — this module never emits it. Retrieve it out of band when CI needs it.
- If content is published from a pipeline using the `api_key`, Azure updates `repository_branch` and `repository_url` server-side and `repository_token` cannot be set that way. ⚠️ **`ignore_changes` is not available to a caller of this module** — `lifecycle` is not valid inside a `module` block. The workable shape is to leave all three repository arguments **null** and deploy from your own CI/CD with the `api_key`, which is this suite's recommended pattern anyway and removes the drift rather than suppressing it.
- Static Web Apps are offered in a **subset of regions**; an unsupported `location` is rejected.

## 🔑 Required Azure RBAC Roles / Permissions

- **Website Contributor** on the target resource group (create/update/delete the Static Web App), or a custom role granting `Microsoft.Web/staticSites/*` scoped to the resource group.
- When assigning a **user-assigned** identity, the caller also needs `Microsoft.ManagedIdentity/userAssignedIdentities/*/assign/action` on those identities.

## Azure Prerequisites

- The `Microsoft.Web` resource provider registered on the subscription.
- An existing resource group in a supported US Azure region.
- For a private app, managed identity, or basic authentication — the **Standard** tier (not available on Free).
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module declares none of these.

## 📁 Module Structure

```text
terraform-azurerm-static-web-app/
├── providers.tf     # required_version + azurerm ~> 4.0; no provider block
├── variables.tf     # name, rg, location, sku, exposure toggles, identity, basic_auth, repository_*, tags, timeouts
├── main.tf          # azurerm_static_web_app.this + dynamic identity / basic_auth / timeouts
├── outputs.tf       # id, name, default_host_name, identity_principal_id, identity_tenant_id
├── README.md        # this document
├── SCOPE.md         # cross-module contract
├── LICENSE          # MIT
└── .gitignore       # canonical Terraform ignore set
```

## ⚙️ Quick Start

```hcl
provider "azurerm" {
  features {}
}

module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-portal-prod-eastus2"
  resource_group_name = "rg-web-prod-eastus2"
  location            = "eastus2"
}
```

> ℹ️ The caller configures the provider, authentication, and the mandatory `features {}` block — the module never does.
> 🔒 This empty call produces a **private, Standard-tier** app. To publish content, retrieve the `api_key` out of band and use it from your pipeline.
> ℹ️ Pin the module by immutable tag (`?ref=v1.0.0`), never a branch.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | From |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / resource group (`location`) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Static Web App Resource ID | custom-domain, function-registration, private-endpoint, diagnostics, role-assignments |
| `name` | Static Web App name | tagging, diagnostics |
| `default_host_name` | Default host name (`<name>.azurestaticapps.net`) | custom-domain CNAME, site URL |
| `identity_principal_id` | System-assigned identity principal ID (null when none) | role-assignments |
| `identity_tenant_id` | System-assigned identity tenant ID (null when none) | reference |

## 📚 Example Library

<details><summary><strong>1 · Minimal (private, Standard tier)</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-min-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
}
```

> 🔒 The empty call is private (`public_network_access_enabled = false`) on the Standard tier. Attach a private endpoint to serve it, or set `public_network_access_enabled = true` to expose it publicly.
</details>

<details><summary><strong>2 · Free plan — and what it forfeits</strong></summary>

```hcl
module "swa" {
  source                        = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                          = "swa-free-eastus2"
  resource_group_name           = "rg-web-eastus2"
  location                      = "eastus2"
  sku_tier                      = "Free"
  sku_size                      = "Free"
  public_network_access_enabled = true
}
```

> ⚠️ **What the Free plan actually forfeits**, per Microsoft's plan comparison: private endpoints, password protection (`basic_auth`), bring-your-own-Functions, custom authentication registrations, IP range restrictions, custom roles via serverless functions, and the SLA. Quotas drop too — 3 preview environments rather than 10, and 10 apps per subscription rather than 100.
>
> ℹ️ **Managed identity is not among them.** Microsoft's comparison does not list identity as Standard-only, so this module makes no such claim.
>
> ℹ️ Set `sku_tier` and `sku_size` to the same value — they are two different API fields and a mismatch is accepted, then reported through `sku_tier_and_size_disagree`. Because private endpoints and IP restrictions are both Standard-only, a Free app with `public_network_access_enabled = false` has no documented route to it; that is reported through `unreachable_with_no_supported_remedy`, not refused.
</details>

<details><summary><strong>3 · Application settings</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-appsettings-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  app_settings = {
    API_BASE_URL = "https://api.example.internal"
    FEATURE_FLAG = "beta"
  }
}
```

> ⚠️ Do not place secrets in `app_settings` in plaintext — reference a Key Vault secret or provision the value out of band. Settings are visible to anyone with read access to the app.
</details>

<details><summary><strong>4 · Basic auth on preview environments (recommended)</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-preview-guard-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"

  preview_environments_enabled = true
  basic_auth = {
    password     = var.preview_password # provision out of band; never commit a literal
    environments = "StagingEnvironments"
  }
}
```

> 🔒 Keeps preview/staging builds behind a password while production stays public. `basic_auth` is a sensitive input; supply `password` from a Key Vault reference or a `TF_VAR_`.
</details>

<details><summary><strong>5 · Basic auth on all environments</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-locked-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  basic_auth = {
    password     = var.site_password
    environments = "AllEnvironments"
  }
}
```

> 🔒 Password-protects production as well as preview builds — use for internal or pre-launch sites.
</details>

<details><summary><strong>6 · Preview environments enabled</strong></summary>

```hcl
module "swa" {
  source                       = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                         = "swa-previews-eastus2"
  resource_group_name          = "rg-web-eastus2"
  location                     = "eastus2"
  preview_environments_enabled = true
}
```

> ⚠️ Preview environments publish additional public URLs from pull-request/feature branches. Pair this with basic authentication (Example 4) unless the previews are meant to be public.
</details>

<details><summary><strong>7 · System-assigned managed identity</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-msi-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  identity = {
    type = "SystemAssigned"
  }
}

# module.swa.identity_principal_id is the principal for role assignments.
```

> 🪪 The app authenticates to Key Vault / Storage / a linked backend with its own identity — no embedded credentials.
</details>

<details><summary><strong>8 · User-assigned managed identity</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-uami-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  identity = {
    type         = "UserAssigned"
    identity_ids = [var.user_assigned_identity_id]
  }
}
```

> ℹ️ `identity_ids` is required when `type` includes `UserAssigned`. Use `"SystemAssigned, UserAssigned"` to attach both.
</details>

<details><summary><strong>9 · Explicitly public (opt-out of private default)</strong></summary>

```hcl
module "swa" {
  source                        = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                          = "swa-public-eastus2"
  resource_group_name           = "rg-web-eastus2"
  location                      = "eastus2"
  public_network_access_enabled = true
}
```

> ⚠️ Opens the app to the public internet. Leave this `false` (the default) and attach a private endpoint for a private site.
</details>

<details><summary><strong>10 · Repository-linked built-in build</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-gh-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  repository_url      = "https://github.com/microsoftexpert/my-static-site"
  repository_branch   = "main"
  repository_token    = var.repository_token # sensitive; provision out of band
}
```

> 🔒 `repository_token` is a sensitive input — supply it from a Key Vault reference or `TF_VAR_repository_token`, never a literal. All three `repository_*` values are required together.
</details>

<details><summary><strong>11 · Tagged app</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-tagged-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
  tags = {
    workload    = "marketing-site"
    environment = "prod"
    owner       = "web-platform"
  }
}
```
</details>

<details><summary><strong>12 · <code>for_each</code> — an app per environment</strong></summary>

```hcl
module "swa" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  for_each = toset(["dev", "test", "prod"])

  name                = "swa-portal-${each.key}-eastus2"
  resource_group_name = "rg-web-${each.key}-eastus2"
  location            = "eastus2"
  tags                = { environment = each.key }
}
```
</details>

<details><summary><strong>13 · Wire the custom-domain and function-registration siblings</strong></summary>

```hcl
module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-composed-eastus2"
  resource_group_name = "rg-web-eastus2"
  location            = "eastus2"
}

# Custom domain (sibling module) — point its CNAME at default_host_name:
module "swa_domain" {
  source             = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app-custom-domain.git?ref=v1.0.0"

  validation_type              = "cname-delegation"
  static_web_app_id  = module.swa.id
  domain_name        = "www.example.com"
  # CNAME target: module.swa.default_host_name
}

# Linked backend (sibling module):
module "swa_backend" {
  source                 = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app-function-app-registration.git?ref=v1.0.0"
  static_web_app_id      = module.swa.id
  function_app_id        = var.linked_function_app_id
}
```

> ℹ️ This module owns only the app. Custom domains and linked backends are independently versioned sibling modules consuming this app's `id`.
</details>

<details><summary><strong>14 · 🏗️ End-to-end composition</strong></summary>

A resource group, an identity-enabled private Static Web App, and the note for a linked backend.

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"
  name     = "rg-web-prod-eastus2"
  location = "eastus2"
}

module "swa" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-static-web-app.git?ref=v1.0.0"
  name                = "swa-portal-prod-eastus2"
  resource_group_name = module.rg.name
  location            = module.rg.location

  # Hardened: private + Standard (both defaults), with a system-assigned identity.
  identity = {
    type = "SystemAssigned"
  }

  # Password-protect preview builds:
  preview_environments_enabled = true
  basic_auth = {
    password     = var.preview_password
    environments = "StagingEnvironments"
  }

  tags = { environment = "prod", workload = "portal" }
}

# Grant the app's identity read access to a Key Vault (sibling module):
module "swa_kv_reader" {
  source       = "git::https://github.com/microsoftexpert/terraform-azurerm-role-assignments.git?ref=v1.0.0"
  scope        = var.key_vault_id
  role_assignments = {
    swa_secrets = {
      role_definition_name = "Key Vault Secrets User"
      principal_id         = module.swa.identity_principal_id
    }
  }
}

output "swa_url" {
  value = "https://${module.swa.default_host_name}"
}
```

> 💡 The app is private by default; its managed identity (`module.swa.identity_principal_id`) is wired into a role-assignment sibling, and a linked backend / custom domain attach to `module.swa.id`.
</details>

## 📥 Inputs

| Name | Type | Required | Default | Description |
|---|---|:---:|---|---|
| `name` | `string` | ✅ | — | Static Web App name. Immutable. |
| `resource_group_name` | `string` | ✅ | — | Containing resource group. Immutable. |
| `location` | `string` | ✅ | — | Azure region. Immutable. |
| `sku_tier` | `string` | — | `"Standard"` | `Free` or `Standard`. Must match `sku_size`. |
| `sku_size` | `string` | — | `"Standard"` | `Free` or `Standard`. Must match `sku_tier`. |
| `public_network_access_enabled` | `bool` | — | `false` | Public reachability (Standard only). |
| `preview_environments_enabled` | `bool` | — | `false` | Preview/staging environments. |
| `configuration_file_changes_enabled` | `bool` | — | `true` | Allow config-file changes to take effect. |
| `app_settings` | `map(string)` | — | `{}` | Application settings (no plaintext secrets). |
| `identity` | `object` | — | `null` | Managed identity (Standard only). |
| `basic_auth` | `object` | — | `null` | Basic authentication (**sensitive**; Standard only). |
| `repository_url` | `string` | — | `null` | Built-in build source URL. |
| `repository_branch` | `string` | — | `null` | Built-in build branch. |
| `repository_token` | `string` | — | `null` | Repo admin token (**sensitive**). |
| `tags` | `map(string)` | — | `{}` | Tags. |
| `timeouts` | `object` | — | `null` | Optional timeouts. |

<details><summary><strong>Full variable schemas</strong></summary>

```hcl
variable "sku_tier" { type = string, default = "Standard" }  # Free | Standard (must equal sku_size)
variable "sku_size" { type = string, default = "Standard" }  # Free | Standard (must equal sku_tier)

variable "public_network_access_enabled" { type = bool, default = false } # provider default is true; private endpoints (the way to serve a private app) are Standard-only
variable "preview_environments_enabled"  { type = bool, default = false }

variable "identity" {
  type = object({
    type         = string             # SystemAssigned | UserAssigned | "SystemAssigned, UserAssigned"
    identity_ids = optional(set(string))
  })
  default = null
}

variable "basic_auth" {
  type = object({
    password     = string             # secret — provision out of band
    environments = optional(string, "StagingEnvironments") # AllEnvironments | StagingEnvironments
  })
  default   = null
  sensitive = true
}

variable "repository_url"    { type = string, default = null }
variable "repository_branch" { type = string, default = null }
variable "repository_token"  { type = string, default = null, sensitive = true }
```
</details>

## 🧾 Outputs

| Output | Description | Notes |
|---|---|---|
| `id` | Static Web App Resource ID | Emitted first. |
| `name` | Static Web App name | — |
| `location` | Azure region, in the canonical form Azure uses. | Read from the resource, not `var.location`. |
| `default_host_name` | Default host name | CNAME target for a custom domain; its **suffix** gives the private DNS zone name a private endpoint needs. |
| `resource_group_name` | The resource group. Force-new. | Composition |
| `identity_type` | The configured identity type | **All three are legal on `~> 4.0`**; 5.0 drops the combined value |
| `sku_tier` | The plan tier (`Sku.Tier`) | **Not force-new** - plans change in place |
| `sku_size` | The SKU size (`Sku.Name`) | A **different** API field from `sku_tier` |
| `sku_tier_and_size_disagree` | Whether the two were set differently | Reported, not refused |
| `is_free_plan` | Whether the app is on the Free plan | Known at plan time |
| `standard_only_features_unavailable` | The documented Standard-only features this plan forfeits | Empty on Standard |
| `preview_environment_limit` | 3 on Free, 10 on Standard | Microsoft's published quota |
| `public_network_access_enabled` | Public reachability | Module default **false**; provider default true |
| `unreachable_with_no_supported_remedy` | Free plan with public access disabled | Reported, not refused |
| `preview_environments_enabled` | Preview builds | Module default **false**; provider default true |
| `uses_password_protection` | Presence only, never the password | Wrapped in `nonsensitive()` |
| `password_protection_scope` | `StagingEnvironments` / `AllEnvironments` / null | Wrapped in `nonsensitive()` |
| `uses_repository_integration` | Whether the built-in build pipeline is configured | False is the recommended shape |
| `app_settings_keys` | The setting KEYS - never the values | Values are plaintext on the resource |
| `api_key_is_read_on_every_refresh` | Always `true` - **plan access is credential access** | The key is not emitted |
| `bring_your_own_functions_requires_standard` | Always `true` | Prerequisite for the sibling module |
| `the_plan_gates_features_and_the_provider_enforces_none_of_it` | Always `true` | The dangerous shape: no error |
| `destroying_this_takes_the_credential_and_the_hostname` | Always `true` | |
| `identity_principal_id` | System-assigned identity principal ID | Null when no identity; conditional. |
| `identity_tenant_id` | System-assigned identity tenant ID | Null when no identity; conditional. |

> The deployment `api_key` and the input `repository_token` are secrets and are **not** emitted.

## 🧠 Architecture Notes

- **Standalone by design.** This module owns only `azurerm_static_web_app.this`. Custom domains and function-app (linked backend) registrations are separate, independently versioned sibling modules wired to this app's `id` — so a domain change never re-plans the app and vice versa.
- **Immutable identity fields.** `name`, `resource_group_name`, and `location` force replacement when changed. Choose stable, convention-driven names.
- **Tier coherence.** `sku_tier` and `sku_size` must be equal. The module defaults both to `Standard` so the private default, managed identity, and basic authentication all work in the empty call; selecting `Free` requires `public_network_access_enabled = true`.
- **Secrets are inputs, never outputs.** `basic_auth` (whole object) and `repository_token` are `sensitive` inputs — provision them out of band. The computed `api_key` is never surfaced; retrieve it out of band when a pipeline publishes content.
- **`basic_auth` rendering.** The optional `basic_auth` block is rendered from a sensitive object without ever letting the password drive `for_each`, so plans stay clean and the secret stays redacted.
- **Pipeline drift, and the fix that is unavailable.** Publishing via the `api_key` updates `repository_branch` / `repository_url` server-side. The usual remedy, `lifecycle { ignore_changes = [...] }`, **cannot be applied by a caller of this module**, because `lifecycle` is not valid inside a `module` block. Leave the three repository arguments null instead: the drift only exists if they are set, and this suite's recommended deployment pattern does not set them.
- **`features {}` dependence.** No `provider {}` block here; the caller configures `provider "azurerm" { features {} }`.

## 🧱 Design Principles

| Concern | Secure default (empty call) | Opt-out / opt-in |
|---|---|---|
| Public network access | `public_network_access_enabled = false` | set `true` (or select `Free`) |
| SKU | `Standard` (supports private access, identity, basic auth) | set `sku_tier`/`sku_size` to `Free` |
| Preview environments | `preview_environments_enabled = false` | set `true` |
| Identity | Prefer managed identity over embedded credentials | set the `identity` block |
| Basic auth | Off; when set, scoped to `StagingEnvironments` | set `environments = "AllEnvironments"` |
| Secret handling | `basic_auth` + `repository_token` sensitive; `api_key` never emitted | — |

## 🚀 Runbook

```powershell
cd terraform-azurerm-static-web-app
terraform init -backend=false
terraform validate
terraform fmt -check
Remove-Item -Recurse -Force .terraform -ErrorAction SilentlyContinue
```

> Pin the module by tag (`?ref=v1.0.0`), never a branch. Plan-only during authoring; a human runs `plan`/`apply` from CI.

## 🧪 Testing

The offline proof gate — `terraform init -backend=false`, `terraform validate`, `terraform fmt -check` — proves the configuration is type-correct against the pinned `azurerm ~> 4.0` schema (including the `sku_tier`/`sku_size`, `identity.type`, and `basic_auth.environments` validations) and canonically formatted, with no cloud calls. What it does not exercise: region availability; **the plan's feature gates, which no part of the provider enforces at any stage** — a Free-plan app configured with `basic_auth` applies cleanly and simply lacks the feature; private-endpoint reachability; and identity role propagation. The first two are the ones to watch, because neither produces an error at any point.

## 💬 Example Output

```console
$ terraform output
default_host_name     = "swa-portal-prod-eastus2.azurestaticapps.net"
id                    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-web-prod-eastus2/providers/Microsoft.Web/staticSites/swa-portal-prod-eastus2"
identity_principal_id = "11111111-2222-3333-4444-555555555555"
identity_tenant_id    = "00000000-0000-0000-0000-000000000000"
name                  = "swa-portal-prod-eastus2"
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A `basic_auth` block on a Free app does nothing | Password protection is a **Standard-plan** feature. The provider does not check the plan, so the configuration applies cleanly and the control is simply absent. | Move the app to `Standard` — an in-place change, since `sku_tier` is not force-new. Read `standard_only_features_unavailable` first. |
| A Free app with public access disabled is unreachable | Private endpoints and IP restrictions are both Standard-only, so there is no documented route to it. **Nothing rejects this combination** — it is reported through `unreachable_with_no_supported_remedy`. | Move to `Standard` and attach a private endpoint, or set `public_network_access_enabled = true`. |
| `name` rejected at `terraform validate` | The provider's regex is `^[0-9a-zA-Z-]{1,60}$` — letters, digits and hyphens only. | Remove underscores, dots and spaces. |
| `basic_auth.password` rejected although it looks strong | The symbol must come from a **fixed set**; a hyphen or underscore does not count. | Include one of `! @ # $ % ^ & * ( ) , . ? " : { } | < >`. |
| Only one of the three repository arguments set | They are mutually `RequiredWith` in the provider. | Supply all three, or none — and prefer none, deploying from your own CI/CD with the `api_key`. |
| A plan shows a diff on the linked function app that nobody wrote | Registering a backend rewrites that app's authentication to AuthV2. | See the `terraform-azurerm-static-web-app-function-app-registration` module's *Architecture Notes*. |
| `sku_size`/`sku_tier` mismatch error | The two values differ | Set both to the same value (`Free` or `Standard`). |
| Site unreachable after apply | `public_network_access_enabled = false` with no private endpoint | Attach a private endpoint, or set the flag `true`. |
| Preview URLs are public | `preview_environments_enabled = true` with no basic auth | Add `basic_auth` scoped to `StagingEnvironments`. |
| Perpetual diff on `repository_*` | The pipeline publishes via `api_key`, and Azure updates those fields server-side | **`ignore_changes` is unavailable to a module caller** (`lifecycle` is invalid inside a `module` block). Leave all three repository arguments null and deploy with the `api_key`. |
| `AuthorizationFailed` | Missing Static Web App permissions | Grant **Website Contributor** on the resource group. |
| Plan wants replacement | `name`, `resource_group_name`, or `location` changed | These are immutable; expect replacement. |
| Region rejected | `location` is not a supported Static Web App region | Choose a supported region (for example `eastus2`, `westus2`, `centralus`). |

## 🔗 Related Docs

- Provider resource: [`azurerm_static_web_app`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/static_web_app)
- Sibling modules: `terraform-azurerm-static-web-app-custom-domain`, `terraform-azurerm-static-web-app-function-app-registration`, `terraform-azurerm-private-endpoint`, `terraform-azurerm-user-assigned-identity`, `terraform-azurerm-role-assignments`, `terraform-azurerm-resource-group`
- This module's cross-module contract: [`SCOPE.md`](./SCOPE.md)

---
> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
