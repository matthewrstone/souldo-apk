# frozen_string_literal: true

# Structured fact `apk` for Alpine Linux nodes — a Claude jam
#
# Shape:
#   apk => {
#     available_updates => [
#       { name => 'curl', installed => '8.4.0-r0', available => '8.5.0-r0', arch => 'x86_64' },
#     ],
#     update_count => 1,
#     repos => [
#       { url => 'https://dl-cdn.alpinelinux.org/alpine/v3.21/main', enabled => true,  priority => 1, tag => nil },
#       { url => 'https://dl-cdn.alpinelinux.org/alpine/edge/testing', enabled => false, priority => 3, tag => 'edge' },
#     ],
#   }
#
# Notes:
# - available_updates reads the local apk index; freshness depends on the
#   `apk update` cron managed by the apk class (index_refresh_minutes).
# - priority is the position in /etc/apk/repositories (1 = first listed).
#   apk itself has no numeric priorities; order and @tags govern selection.
# - Disabled repos are commented-out lines that still look like repo sources.
Facter.add(:apk) do
  confine { File.executable?('/sbin/apk') }

  setcode do
    fact = { 'available_updates' => [], 'repos' => [] }

    # --- available updates ----------------------------------------- a Claude jam
    # apk list --upgradable lines look like:
    #   curl-8.5.0-r0 x86_64 {curl} (curl) [upgradable from: curl-8.4.0-r0]
    out = Facter::Core::Execution.execute('/sbin/apk list --upgradable', on_fail: '')
    out.each_line do |line|
      m = line.match(/^(\S+)-(\d[^-\s]*-r\d+)\s+(\S+).*\[upgradable from:\s+\S+?-(\d[^-\s]*-r\d+)\]/)
      next unless m

      fact['available_updates'] << {
        'name'      => m[1],
        'available' => m[2],
        'arch'      => m[3],
        'installed' => m[4],
      }
    end
    fact['update_count'] = fact['available_updates'].length

    # --- repositories ----------------------------------------------
    repo_file = '/etc/apk/repositories'
    if File.readable?(repo_file)
      priority = 0
      File.readlines(repo_file).each do |line|
        stripped = line.strip
        next if stripped.empty?

        enabled = !stripped.start_with?('#')
        candidate = enabled ? stripped : stripped.sub(/\A#+\s*/, '')

        # Treat commented lines as disabled repos only if they look like repo
        # sources (URL or local path); skip plain comments.
        next unless candidate =~ %r{\A(@\S+\s+)?(https?://|ftp://|/)}

        tag = nil
        if (tm = candidate.match(/\A@(\S+)\s+(.*)\z/))
          tag = tm[1]
          candidate = tm[2].strip
        end

        priority += 1
        fact['repos'] << {
          'url'      => candidate,
          'enabled'  => enabled,
          'priority' => priority,
          'tag'      => tag,
        }
      end
    end

    fact
  end
end
