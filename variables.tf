###############################################################################
# Primary identity
#
# A Static Web App is a Microsoft.Web/staticSites resource. Two things shape almost every decision below:
#
#  * THE HOSTING PLAN GATES FEATURES, and Microsoft's own plan comparison is the authority on which. Private
#    endpoints, password protection, custom authentication registrations, IP range restrictions, custom roles
#    via serverless functions, bring-your-own-Functions and the SLA are all Standard-only. Managed identity is
#    NOT listed among them, so this module does not claim it is.
#  * THE RESOURCE HOLDS A DEPLOYMENT CREDENTIAL. `api_key` is a computed, sensitive attribute read on every
#    refresh, which makes plan access credential access. This module does not emit it - see the
#    `api_key_is_read_on_every_refresh` output.
###############################################################################

variable "name" {
  description = <<-EOT
    The name of the Static Web App. Must be unique within the resource group.

    Force-new: changing it destroys and recreates the app, which means a new
    `default_host_name` and a new `api_key`, and any custom domain or private
    endpoint attached to the old app must be re-pointed.

    THE PROVIDER ENFORCES THE NAME SHAPE OFFLINE, with the regex
    `^[0-9a-zA-Z-]{1,60}$`: 1 to 60 characters, letters, digits and HYPHENS
    ONLY. Underscores, dots and spaces are all refused, which is stricter than
    most Azure resources and catches names carried over from other services.
    The check below mirrors it so the message names the rule rather than
    reporting a pattern.

    Note that the name also seeds the default hostname, so it is publicly
    visible on `<name>.<partition>.azurestaticapps.net` unless a custom domain
    is attached.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[0-9a-zA-Z-]{1,60}$", var.name))
    error_message = "name must be 1 to 60 characters of letters, digits and hyphens only - the provider's own schema regex, mirrored here. Underscores, dots and spaces are refused, and the refusal happens at terraform validate rather than at apply."
  }

  validation {
    condition     = !startswith(var.name, "/subscriptions/")
    error_message = "name must be the app's NAME, not its Resource ID. Pass just the last segment."
  }
}

###############################################################################
# Required placement (references an existing resource group; does not create one)
###############################################################################

variable "resource_group_name" {
  description = <<-EOT
    The name of the resource group in which to create the Static Web App. This
    module references an existing resource group; it does not create one.

    Force-new: changing it destroys and recreates the app.

    The force-new marking comes from the provider's shared
    `commonschema.ResourceGroupName()` helper rather than an inline schema
    entry, so it does not appear in a line-based grep of the resource file.
  EOT
  type        = string

  validation {
    condition     = length(trimspace(var.resource_group_name)) > 0
    error_message = "resource_group_name must be non-empty."
  }

  validation {
    condition     = !startswith(var.resource_group_name, "/subscriptions/")
    error_message = "resource_group_name must be the resource group's NAME, not its Resource ID. Pass just the last segment."
  }
}

variable "location" {
  description = <<-EOT
    The Azure region in which to create the Static Web App (for example
    "eastus2", "westus2", "centralus").

    Force-new: changing it destroys and recreates the app.

    STATIC WEB APPS ARE OFFERED IN A SUBSET OF AZURE REGIONS, and the region
    also decides whether MANAGED functions are available - Microsoft documents
    bringing your own Functions app as the route for regions where managed
    functions are not offered. Neither fact is visible to a plan; a region that
    does not offer the service fails at apply.

    Note that a Static Web App's static content is globally distributed on both
    plans regardless of this value. The region determines where the resource and
    its managed API live, not where the content is served from.

    Both spellings are accepted ("eastus2" and "East US 2"); the provider
    normalises the value, so a difference in spelling produces no drift.
  EOT
  type        = string

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must be non-empty."
  }

  validation {
    condition     = !startswith(var.location, "/subscriptions/")
    error_message = "location must be an Azure region name such as eastus2, not a Resource ID."
  }
}

###############################################################################
# SKU - two arguments, two different API fields, one plan
###############################################################################

variable "sku_tier" {
  description = <<-EOT
    The SKU tier of the Static Web App. Allowed values: "Free" or "Standard",
    case-sensitive. Defaults to "Standard"; the provider's own default is
    "Free".

    NOT FORCE-NEW. Microsoft documents moving between plans in place, both
    directions - upgrading Free to Standard at any time, and downgrading if no
    Standard-only feature is in use. So this is an in-place plan change, not a
    replacement.

    WHAT THE STANDARD PLAN GATES, from Microsoft's own plan comparison:
      * PRIVATE ENDPOINTS - unavailable on Free, and the private-endpoint guide
        states the app must be on Standard;
      * PASSWORD PROTECTION (this module's `basic_auth`) - the feature's
        prerequisite is an app on the Standard plan;
      * BRING-YOUR-OWN FUNCTIONS - Free offers managed functions only, which is
        what `terraform-azurerm-static-web-app-function-app-registration`
        needs;
      * CUSTOM authentication provider registrations;
      * IP range restrictions (25 on Standard, unavailable on Free);
      * custom roles assigned by a serverless function;
      * the service-level agreement.

    Quotas differ too: 3 staging environments on Free against 10 on Standard,
    and 10 apps per subscription against 100.

    MANAGED IDENTITY IS NOT ON THAT LIST. Microsoft's plan comparison does not
    mention it, so this module does not claim identity is a Standard-only
    capability - an earlier version of this module did.

    This argument sets the API's `Sku.Tier`. `sku_size` sets `Sku.Name`. They
    are different fields; see `sku_size`.
  EOT
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Free", "Standard"], var.sku_tier)
    error_message = "sku_tier must be Free or Standard (case-sensitive). The Dedicated plan was retired by Microsoft on 31 October 2025 and is not in the provider's enum."
  }
}

variable "sku_size" {
  description = <<-EOT
    The SKU size of the Static Web App. Allowed values: "Free" or "Standard",
    case-sensitive. Defaults to "Standard"; the provider's own default is
    "Free".

    THIS IS A DIFFERENT API FIELD FROM `sku_tier`, not an alias. The provider
    sends `sku_size` as `Sku.Name` and `sku_tier` as `Sku.Tier`, so it is
    possible to configure a mismatched pair - `Sku.Name = "Free"` with
    `Sku.Tier = "Standard"` - and nothing in the provider or in this module
    refuses it.

    Set both to the same value. This module REPORTS a mismatch through the
    `sku_tier_and_size_disagree` output rather than refusing it, because
    neither Microsoft nor the provider publishes what a mismatched pair does,
    and a `validation {}` failure would block `terraform destroy` as well as
    apply. Reporting is the honest option where the behaviour is undefined
    rather than documented.
  EOT
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Free", "Standard"], var.sku_size)
    error_message = "sku_size must be Free or Standard (case-sensitive). Set it to the same value as sku_tier - they are two different API fields (Sku.Name and Sku.Tier) and a mismatch is accepted by both the provider and this module, then reported through the sku_tier_and_size_disagree output."
  }
}

###############################################################################
# Exposure and behaviour (locked-down defaults; each relaxation is an opt-in)
###############################################################################

variable "public_network_access_enabled" {
  description = <<-EOT
    Whether the Static Web App is reachable over the public internet. Defaults
    to false. THE PROVIDER'S OWN DEFAULT IS TRUE; this module diverges to the
    locked-down value, per this suite's secure-by-default convention.

    WITH THIS FALSE AND NO PRIVATE ENDPOINT ATTACHED, THE APP IS NOT REACHABLE
    AT ALL. Microsoft's own private-endpoint guide puts it plainly: once the
    endpoint is in place the application is no longer publicly available and
    the only way to reach it is from inside the virtual network. Attach a
    private endpoint - a sibling module - to serve it privately.

    AND PRIVATE ENDPOINTS ARE A STANDARD-PLAN FEATURE. Microsoft lists them as
    unavailable on Free, with a limit of one on Standard. So disabling public
    access on a Free app leaves no supported route to it. This module reports
    that combination through the `unreachable_with_no_supported_remedy` output
    rather than refusing it: what Microsoft documents is that private endpoints
    require Standard, not that this flag cannot be set on Free, and refusing an
    undocumented combination could reject a configuration someone already owns.

    Note that IP range restrictions - the other way to narrow public access -
    are also Standard-only, and are configured in the app's own configuration
    file rather than through this resource.
  EOT
  type        = bool
  default     = false
}

variable "preview_environments_enabled" {
  description = <<-EOT
    Whether preview (staging) environments are enabled. Defaults to false. The
    provider's own default is true; this module diverges to the closed value.

    Preview environments publish ADDITIONAL, PUBLICLY REACHABLE URLs built from
    pull-request or feature branches. That is the point of the feature, and it
    is also an exposure surface that a review of the production hostname does
    not cover: unreleased code, at a guessable address, with no separate
    approval.

    Enable them explicitly, and pair them with `basic_auth` scoped to
    "StagingEnvironments" so preview builds are not open to the public. That
    pairing is the reason this module's basic-auth default scope is the staging
    one.

    Microsoft's quotas allow 3 preview environments per app on the Free plan
    and 10 on Standard - a limit, not a guarantee, and not something Terraform
    can see.
  EOT
  type        = bool
  default     = false
}

variable "configuration_file_changes_enabled" {
  description = <<-EOT
    Whether changes to the application configuration file (for example
    `staticwebapp.config.json`) are permitted to take effect. Defaults to true,
    matching the provider and the platform.

    This module does NOT diverge to the closed value here, and the reason is
    worth stating: routing, response headers, authentication rules and role
    assignments are normally driven by that file, so freezing it would break
    the ordinary way a Static Web App is configured rather than harden it.

    Set it to false where the deployed configuration must not be changeable by
    whoever can push to the repository - which is a meaningful control, because
    that file governs authentication and routing. It moves configuration
    authority from the repository to the portal, so make sure someone owns the
    portal side before turning it off.
  EOT
  type        = bool
  default     = true
}

variable "app_settings" {
  description = <<-EOT
    A map of application settings (key => value) exposed to the Static Web App
    and its managed functions. Defaults to {}.

    DO NOT PLACE SECRETS HERE. These values are stored on the resource in
    plaintext, are readable by anyone with read access to it, and are written
    into Terraform state. Reference a Key Vault secret, or provision the value
    out of band and pass a reference.

    The provider applies no validation to keys or values beyond the map type,
    so a misspelled key is accepted silently and simply never read by the
    application. This module checks only that keys are non-empty - it cannot
    know which keys an application expects.

    Settings apply to the production environment. Preview environments inherit
    them, so a setting added for a staging build is present in production too.
  EOT
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.app_settings) : length(trimspace(k)) > 0])
    error_message = "each app_settings key must be non-empty."
  }
}

###############################################################################
# Managed identity (preferred over embedded credentials)
###############################################################################

variable "identity" {
  description = <<-EOT
    Optional managed identity for the Static Web App. Prefer a managed identity
    over embedded credentials: use it to grant the app least-privilege access to
    Key Vault, Storage, or a linked backend.

    ALL THREE TYPES ARE LEGAL ON THE PINNED PROVIDER LINE, and that is worth
    knowing because the published documentation describes a narrower set. On
    `~> 4.0` the provider swaps in a helper accepting "SystemAssigned",
    "UserAssigned" AND "SystemAssigned, UserAssigned"; the 5.0 helper drops the
    combined value. The check below mirrors the 4.x set, so a combined identity
    is accepted here and would be refused after a major-version upgrade.

      type         = "SystemAssigned" | "UserAssigned" | "SystemAssigned, UserAssigned"
      identity_ids = set of user-assigned identity Resource IDs. Required when
                     the type includes "UserAssigned"; must be empty otherwise.

    Leave null for no managed identity.

    MICROSOFT DOES NOT LIST MANAGED IDENTITY AS A STANDARD-PLAN FEATURE. Its
    plan comparison names private endpoints, custom authentication, custom roles
    via functions, IP restrictions and the SLA as Standard-only, and says
    nothing about identity. An earlier version of this module claimed identity
    was Standard-only; that claim is not supported by Microsoft's own table and
    has been removed rather than restated.
  EOT
  type = object({
    type         = string
    identity_ids = optional(set(string))
  })
  default = null

  validation {
    condition     = var.identity == null ? true : contains(["SystemAssigned", "UserAssigned", "SystemAssigned, UserAssigned"], var.identity.type)
    error_message = "identity.type must be exactly one of: SystemAssigned, UserAssigned, or \"SystemAssigned, UserAssigned\" (note the comma and space). All three are legal on the pinned ~> 4.0 line; the provider's 5.0 helper drops the combined value, so a configuration using it will need revisiting at that upgrade."
  }

  validation {
    condition     = var.identity == null ? true : (!strcontains(var.identity.type, "UserAssigned") || length(coalesce(var.identity.identity_ids, [])) > 0)
    error_message = "identity.identity_ids must contain at least one user-assigned identity Resource ID when identity.type includes UserAssigned."
  }

  validation {
    condition     = var.identity == null ? true : (var.identity.type != "SystemAssigned" || length(coalesce(var.identity.identity_ids, [])) == 0)
    error_message = "identity.identity_ids must be empty or omitted when identity.type is SystemAssigned - a system-assigned identity is created by Azure and has no ID to supply."
  }

  validation {
    condition = var.identity == null ? true : alltrue([
      for i in coalesce(var.identity.identity_ids, []) :
      can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]ManagedIdentity/userAssignedIdentities/[^/]+$", i))
    ])
    error_message = "each identity.identity_ids entry must be a full user-assigned identity Resource ID of the form /subscriptions/.../providers/Microsoft.ManagedIdentity/userAssignedIdentities/<name>. The provider validates the same shape; the pattern here is anchored so a longer path is refused."
  }
}

###############################################################################
# Password protection (off by default; protects preview/staging builds)
###############################################################################

variable "basic_auth" {
  description = <<-EOT
    Optional password protection for the Static Web App. Off by default (null).
    Microsoft calls this feature password protection; the provider calls the
    block `basic_auth`.

    A STANDARD-PLAN FEATURE. Microsoft's prerequisite for it is an existing
    static web app on the Standard plan, so this does nothing on Free.

    It is also, in Microsoft's own words, a lightweight feature offering a
    limited level of security - a single shared password with no identity
    behind it. For real access control use the built-in authentication, IP
    restrictions, or a private endpoint. Its proper use is keeping preview
    builds out of public view, which is why this module defaults the scope to
    the staging environments.

      password     = the visitor password. THIS IS A SECRET: provision it out of
                     band (for example from a Key Vault reference) and never
                     commit a literal value.
      environments = which environments the credential protects:
                     "StagingEnvironments" (default here - preview builds only)
                     or "AllEnvironments" (production too).

    THE PROVIDER ENFORCES FIVE PASSWORD RULES IN ITS SCHEMA, so they are checked
    at `terraform validate` with no credentials: at least eight characters, and
    at least one lower-case letter, one upper-case letter, one digit and one
    symbol. Microsoft's portal documents the same requirements. The checks below
    mirror them individually so the message names the rule that failed rather
    than listing all five.

    THE SYMBOL SET IS A FIXED LIST, and it is narrower than "punctuation":
    ! @ # $ % ^ & * ( ) , . ? " : { } | < >
    A hyphen, underscore, plus, slash, backslash, semicolon, tilde or square
    bracket does NOT satisfy the rule. A generated passphrase whose only
    non-alphanumeric characters are hyphens is refused, which is the most
    confusing way this check fails.

    The whole block is marked sensitive, so any expression derived from it is
    sensitive too - which is why this module's presence flags are wrapped in
    `nonsensitive()` before being emitted.
  EOT
  type = object({
    password     = string
    environments = optional(string, "StagingEnvironments")
  })
  default   = null
  sensitive = true

  validation {
    condition     = var.basic_auth == null ? true : contains(["AllEnvironments", "StagingEnvironments"], var.basic_auth.environments)
    error_message = "basic_auth.environments must be AllEnvironments or StagingEnvironments (case-sensitive). StagingEnvironments protects preview builds only and is this module's default; AllEnvironments puts the shared password in front of production too."
  }

  validation {
    condition     = var.basic_auth == null ? true : length(var.basic_auth.password) >= 8
    error_message = "basic_auth.password must be at least eight characters. The provider enforces this in its schema, so it is refused at terraform validate."
  }

  validation {
    condition     = var.basic_auth == null ? true : can(regex("[a-z]", var.basic_auth.password))
    error_message = "basic_auth.password must contain at least one lower-case letter - one of the provider's five schema rules."
  }

  validation {
    condition     = var.basic_auth == null ? true : can(regex("[A-Z]", var.basic_auth.password))
    error_message = "basic_auth.password must contain at least one upper-case letter - one of the provider's five schema rules."
  }

  validation {
    condition     = var.basic_auth == null ? true : can(regex("[0-9]", var.basic_auth.password))
    error_message = "basic_auth.password must contain at least one digit - one of the provider's five schema rules."
  }

  validation {
    condition     = var.basic_auth == null ? true : can(regex("[!@#$%^&*(),.?\":{}|<>]", var.basic_auth.password))
    error_message = "basic_auth.password must contain at least one symbol from the provider's fixed set: ! @ # $ % ^ & * ( ) , . ? \" : { } | < >  -  a hyphen, underscore, plus, slash, semicolon, tilde or square bracket does NOT count. A passphrase joined by hyphens is the usual way this rule is failed."
  }
}

###############################################################################
# Source repository (optional; drives the built-in GitHub / Azure DevOps build)
###############################################################################

variable "repository_url" {
  description = <<-EOT
    Optional source repository URL for the Static Web App's built-in build
    pipeline. Defaults to null.

    ALL THREE REPOSITORY ARGUMENTS ARE MUTUALLY REQUIRED. The provider carries
    `RequiredWith` on each of `repository_url`, `repository_token` and
    `repository_branch`, naming the other two - a pairing that is INVISIBLE in
    the binary provider schema. Supply all three or none. This module renders
    each only when set, so leaving them null omits the arguments entirely rather
    than sending empty strings.

    Leave them null and deploy from your own CI/CD using the app's `api_key`
    instead - the recommended pattern in this module suite, because it keeps a
    long-lived repository token out of Terraform state.

    The provider validates that this is an HTTP or HTTPS URL and nothing more;
    it does not check that the repository exists, that the token can reach it,
    or that the branch is present. All three fail at apply.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.repository_url == null ? true : can(regex("^https?://", var.repository_url))
    error_message = "repository_url must be an http:// or https:// URL - the provider applies IsURLWithHTTPorHTTPS and checks nothing else. It does not verify that the repository exists or that the token can reach it."
  }
}

variable "repository_branch" {
  description = <<-EOT
    Optional source repository branch to build from. Defaults to null.

    Required whenever `repository_url` or `repository_token` is set - the
    provider carries `RequiredWith` naming the other two, and the module mirrors
    the all-or-none rule on `repository_token` so the message explains it.

    Validated as non-empty when set, which is what the provider checks. The
    branch's existence is not verified until apply.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.repository_branch == null ? true : length(trimspace(var.repository_branch)) > 0
    error_message = "repository_branch must be non-empty when set - the provider enforces StringIsNotEmpty."
  }
}

variable "repository_token" {
  description = <<-EOT
    Optional repository access token used by the built-in build pipeline.
    Defaults to null.

    THIS IS A SECRET, AND ITS BLAST RADIUS IS NOT LIMITED BY ANY AZURE ROLE. The
    token needs enough repository privilege to create and run the deployment
    workflow, which means whoever holds it can generally alter CI definitions in
    that repository. Provision it out of band - from a Key Vault reference or a
    CI secret - and never commit a literal value.

    Marking it `sensitive = true` REDACTS IT FROM PLAN AND APPLY OUTPUT. IT DOES
    NOT ENCRYPT STATE: the value is written to the state file in plaintext. The
    control that matters is an encrypted, access-controlled remote backend that
    is never a local file in a repository.

    Prefer leaving all three repository arguments null and deploying from your
    own CI/CD with the app's `api_key`. That removes the long-lived token rather
    than protecting it better, which is a categorically stronger position than
    this module can otherwise offer.

    Required whenever `repository_url` or `repository_branch` is set; the
    all-or-none check lives on this variable.
  EOT
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition     = var.repository_token == null ? true : length(trimspace(var.repository_token)) > 0
    error_message = "repository_token must be non-empty when set - the provider enforces StringIsNotEmpty."
  }

  validation {
    condition = (
      (var.repository_url == null && var.repository_branch == null && var.repository_token == null) ||
      (var.repository_url != null && var.repository_branch != null && var.repository_token != null)
    )
    error_message = "repository_url, repository_branch and repository_token must be supplied together or not at all. The provider carries RequiredWith on all three, naming the other two - a rule invisible in the binary schema. This check is placed on repository_token because a validation condition may reference other variables only one-directionally; supplying none of the three is the recommended shape, deploying instead from your own CI/CD with the app's api_key."
  }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
  description = <<-EOT
    Tags to apply to the Static Web App. Defaults to {}.

    The resource uses the provider's ordinary `commonschema.Tags()` helper,
    whose validator enforces three things and no others: at most 50 tags, a key
    of at most 512 characters, and a value of at most 256. All three are
    schema-level, so they are refused at `terraform validate`. There is no
    lower-case rule on this resource type.

    Tags are not force-new, so they are the safe field to correct on a live app.
  EOT
  type        = map(string)
  default     = {}

  validation {
    condition     = length(var.tags) <= 50
    error_message = "at most 50 tags can be applied to a resource - the provider's shared tag validator enforces this at terraform validate."
  }

  validation {
    condition     = alltrue([for k in keys(var.tags) : length(k) <= 512])
    error_message = "each tag key must be at most 512 characters - the provider's shared tag validator enforces this at terraform validate."
  }

  validation {
    condition     = alltrue([for v in values(var.tags) : length(v) <= 256])
    error_message = "each tag value must be at most 256 characters - the provider's shared tag validator enforces this at terraform validate."
  }
}

variable "timeouts" {
  description = <<-EOT
    Optional operation timeouts as Go duration strings. Omit to use the
    provider's defaults, which are 30 minutes for create, update and delete, and
    5 minutes for read.

    These are ordinary control-plane timeouts. Creating a Static Web App is
    fast; what takes time afterwards is the first build, which this resource
    does not wait for and cannot report on.

    A destroy removes the app, its deployment credential and every preview
    environment. Custom domains and private endpoints attached to it are
    separate resources and must be handled in their own right.

    Values are Go duration strings such as "30m"; a bare number is not accepted.
    Note that this object type silently discards any key it does not declare, so
    a misspelled field name produces no error.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null

  validation {
    condition = var.timeouts == null || alltrue([
      for d in [
        try(var.timeouts.create, null),
        try(var.timeouts.read, null),
        try(var.timeouts.update, null),
        try(var.timeouts.delete, null),
      ] : d == null || can(regex("^[0-9]+([.][0-9]+)?(ns|us|ms|s|m|h)$", d))
    ])
    error_message = "each timeouts value must be a Go duration string such as \"30m\" or \"1h\"; a bare number is not accepted. The provider's own defaults here are 30 minutes for create, update and delete, and 5 minutes for read."
  }
}
