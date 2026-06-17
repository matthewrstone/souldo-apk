# frozen_string_literal: true

require 'puppet/provider/package'

# Package provider for apk, the Alpine Linux package manager — a Claude jam
# Distributed via pluginsync from the control repo; becomes the default
# package provider on Alpine nodes.
Puppet::Type.type(:package).provide :apk, parent: Puppet::Provider::Package do
  desc "Package management via `apk`, the Alpine Linux package manager.

    This provider supports the `install_options` attribute, which allows
    repository pinning, e.g. `install_options => ['--repository=http://dl-cdn.alpinelinux.org/alpine/edge/testing']`."

  commands apk: 'apk'

  defaultfor 'os.name' => :alpine
  confine    'os.name' => :alpine

  has_feature :installable, :uninstallable, :upgradeable, :versionable, :install_options

  # apk info -v lines look like: musl-1.2.5-r0
  # Version starts at the first dash followed by a digit; release suffix is -rN.
  PKG_LINE = /^(.+)-(\d[^-]*(?:-r\d+)?)$/.freeze

  def self.instances
    packages = []
    execpipe([command(:apk), 'info', '-v']) do |pipe|
      pipe.each_line do |line|
        m = PKG_LINE.match(line.chomp)
        next unless m

        packages << new(name: m[1], ensure: m[2], provider: :apk)
      end
    end
    packages
  rescue Puppet::ExecutionFailure
    raise Puppet::Error, _('Could not list installed apk packages')
  end

  def query
    self.class.instances.find { |pkg| pkg.name == @resource[:name] }&.properties
  end

  def install
    should = @resource.should(:ensure)
    args = ['add']
    args += install_options if @resource[:install_options]
    args << if should.is_a?(String)
              # apk pinning: apk add pkg=1.2.3-r0 (version must exist in an enabled repo)
              "#{@resource[:name]}=#{should}"
            else
              @resource[:name]
            end
    apk(*args)
  end

  def uninstall
    apk('del', @resource[:name])
  end

  def update
    args = ['add', '--upgrade']
    args += install_options if @resource[:install_options]
    args << @resource[:name]
    apk(*args)
  end

  # Reads the local apk index. Keep the index fresh (e.g. a daily
  # `apk update` cron, or an exec with schedule) for `ensure => latest`
  # to be meaningful.
  def latest
    name = @resource[:name]
    output = apk('search', '--exact', name)
    versions = output.each_line.filter_map do |line|
      m = PKG_LINE.match(line.chomp)
      m[2] if m && m[1] == name
    end
    return versions.max_by { |v| Gem::Version.new(v.tr('-', '.').delete('r')) } unless versions.empty?

    # Fall back to installed version if the index has no entry
    query&.fetch(:ensure, nil)
  end

  def install_options
    join_options(@resource[:install_options])
  end
end
