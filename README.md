# souldo-apk

apk support for Puppet on Alpine Linux: a `package` provider, a structured `apk` fact, and managed index refresh. Core puppet ships none of this, so Alpine agents can't manage packages without it.

Provider modernized from the archived `puppetlabs-apk` (0.1.0, 2016) for puppet 7/8 and structured facts. *A Claude jam.*

## What's included

**`package` provider (`apk`)** — default on Alpine. Install, uninstall, upgrade, exact version pins (`pkg=1.2.3-r0` syntax), and `install_options` for repo pinning.

**Structured fact `apk`** — available updates and repository inventory:

```yaml
apk:
  update_count: 2
  available_updates:
    - name: curl
      installed: 8.4.0-r0
      available: 8.5.0-r0
      arch: x86_64
  repos:
    - url: https://dl-cdn.alpinelinux.org/alpine/v3.21/main
      enabled: true
      priority: 1
      tag: ~
    - url: https://dl-cdn.alpinelinux.org/alpine/edge/testing
      enabled: false
      priority: 3
      tag: edge
```

`priority` is the position in `/etc/apk/repositories` (1 = first listed) — apk has no numeric priorities; order and `@tags` govern selection. Disabled repos are commented-out source lines.

**`apk` class** — manages the index refresh cron that keeps `ensure => latest` and the fact accurate:

```puppet
include apk                                  # default: hourly refresh
class { 'apk': index_refresh_minutes => 30 } # every 30 minutes
class { 'apk': index_refresh_minutes => 360 }# every 6 hours (minute randomized per node)
class { 'apk': index_refresh_minutes => 0 }  # disable the cron entry
```

**Repository management** — set `apk::repos` to manage `/etc/apk/repositories` **authoritatively** (the file will contain exactly the declared entries; undeclared repos are removed). Leave it unset to leave the file alone.

```yaml
apk::repos:
  main:
    url: https://dl-cdn.alpinelinux.org/alpine/v3.21/main
    priority: 1
  community:
    url: https://dl-cdn.alpinelinux.org/alpine/v3.21/community
    priority: 2
  testing:
    url: https://dl-cdn.alpinelinux.org/alpine/edge/testing
    tag: testing      # renders "@testing url"; install with package@testing
    enabled: false    # rendered commented-out (disabled)
    priority: 50
```

Semantics: `priority` is the sort order in the file (lower = earlier; apk prefers earlier repos — there are no numeric priorities in apk itself, which is why this module models priority as position). `enabled: false` keeps the entry but comments it out. `ensure: absent` drops an entry inherited from a lower hiera layer. `url` defaults to the hash key. Repo changes trigger an immediate `apk update`, and ordering ensures repo changes land before any `package` resources in the same run.

## Usage

Drop the module into your control repo (or Puppetfile). The provider and fact ship to agents via pluginsync on their first run; `include apk` in the Alpine profile to manage index refresh. The class is a no-op on non-Alpine nodes, so it's safe in mixed node groups.

```puppet
package { 'htop':
  ensure          => installed,
  install_options => ['--repository=http://dl-cdn.alpinelinux.org/alpine/edge/testing'],
}
```

## Notes

- The fact's `available_updates` reads the local apk index — its freshness equals your `index_refresh_minutes` setting.
- Version pins only install while that exact version exists in an enabled repo (Alpine drops old versions; pin release branches for reproducibility).
- The cron resource uses busybox `crontab`; ensure `crond` is enabled (`rc-update add crond default && rc-service crond start`).
- Requires puppet >= 7.0.0 < 9.0.0. No module dependencies.

## License

Apache-2.0
