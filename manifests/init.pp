# @summary Alpine apk housekeeping: index refresh cron and repository
#   management. The package provider and structured fact ship via pluginsync
#   automatically; include this class to control index freshness and repos.
#   -- a Claude jam
#
# @param index_refresh_minutes
#   Interval in minutes between `apk update` runs (keeps `ensure => latest`
#   and the apk.available_updates fact accurate). Set 0 to disable the cron
#   entry entirely. Values of 60 or more are rounded down to whole hours,
#   with a per-node randomized minute to avoid mirror thundering herd.
#
# @param repos
#   When set, /etc/apk/repositories is managed **authoritatively**: it will
#   contain exactly the declared entries (sorted by priority, then name) and
#   nothing else. When undef (default), the file is left untouched.
#   Each value is an Apk::Repo hash: url (defaults to the key), enabled
#   (default true; false renders the line commented out), priority (default
#   100; lower sorts earlier, and earlier position is what apk prefers),
#   tag (renders "@tag url"), ensure ('absent' drops the entry — handy for
#   knocking out an inherited hiera layer).
#
# @example Refresh every 30 minutes, no repo management
#   class { 'apk': index_refresh_minutes => 30 }
#
# @example Manage repos via hiera
#   apk::repos:
#     main:
#       url: https://dl-cdn.alpinelinux.org/alpine/v3.21/main
#       priority: 1
#     community:
#       url: https://dl-cdn.alpinelinux.org/alpine/v3.21/community
#       priority: 2
#     testing:
#       url: https://dl-cdn.alpinelinux.org/alpine/edge/testing
#       tag: testing
#       enabled: false
#       priority: 50
class apk (
  Integer[0]                           $index_refresh_minutes = 60,
  Optional[Hash[String[1], Apk::Repo]] $repos                 = undef,
) {
  # No-op on non-Alpine nodes so the class is safe in mixed node groups.
  if $facts['os']['name'] == 'Alpine' {
    # --- index refresh cron ---------------------------------------
    if $index_refresh_minutes == 0 {
      cron { 'apk index refresh':
        ensure => absent,
      }
    } elsif $index_refresh_minutes < 60 {
      cron { 'apk index refresh':
        ensure  => present,
        command => '/sbin/apk update --quiet',
        user    => 'root',
        minute  => "*/${index_refresh_minutes}",
      }
    } else {
      $hours = $index_refresh_minutes / 60
      cron { 'apk index refresh':
        ensure  => present,
        command => '/sbin/apk update --quiet',
        user    => 'root',
        minute  => fqdn_rand(60, 'apk index refresh'),
        hour    => "*/${hours}",
      }
    }

    # --- repository management ------------------------------------
    if $repos =~ NotUndef {
      $managed = $repos.filter |$name, $repo| {
        $repo['ensure'] ? { 'absent' => false, default => true }
      }

      $sorted_names = $managed.keys.sort |$a, $b| {
        $pa = $managed[$a]['priority'] ? { undef => 100, default => $managed[$a]['priority'] }
        $pb = $managed[$b]['priority'] ? { undef => 100, default => $managed[$b]['priority'] }
        if $pa == $pb {
          compare($a, $b)
        } else {
          compare($pa, $pb)
        }
      }

      $lines = $sorted_names.map |$name| {
        $repo    = $managed[$name]
        $url     = $repo['url'] ? { undef => $name, default => $repo['url'] }
        $tagpart = $repo['tag'] ? { undef => '', default => "@${repo['tag']} " }
        $prefix  = $repo['enabled'] ? { false => '#', default => '' }
        "${prefix}${tagpart}${url}"
      }

      $header = '# Managed by Puppet (souldo-apk) -- changes will be overwritten -- a Claude jam'

      file { '/etc/apk/repositories':
        ensure  => file,
        owner   => 'root',
        group   => 'root',
        mode    => '0644',
        content => join([$header] + $lines + [''], "\n"),
      }

      # Refresh the index immediately when repos change, so packages from a
      # newly added repo are installable in the same run.
      exec { 'apk update after repo change':
        command     => '/sbin/apk update --quiet',
        refreshonly => true,
        subscribe   => File['/etc/apk/repositories'],
      }

      # Make sure repo changes land before any package operations.
      File['/etc/apk/repositories'] -> Package <| |>
      Exec['apk update after repo change'] -> Package <| |>
    }
  }
}
