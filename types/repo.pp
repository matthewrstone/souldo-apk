# Repository entry for the apk class — a Claude jam
#
# url      Source URL or local path. Defaults to the hash key if omitted.
# enabled  Rendered normally when true; commented out (disabled) when false.
# priority Sort order in /etc/apk/repositories (lower = earlier = preferred).
#          Entries with equal priority sort by name. Default 100.
# tag      apk repository tag, rendered as "@tag url" (install with pkg@tag).
# ensure   'absent' drops the entry (useful for hiera layer overrides).
type Apk::Repo = Struct[{
  Optional['url']      => String[1],
  Optional['enabled']  => Boolean,
  Optional['priority'] => Integer[0],
  Optional['tag']      => String[1],
  Optional['ensure']   => Enum['present', 'absent'],
}]
