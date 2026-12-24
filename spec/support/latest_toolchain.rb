# What the integration image runs, set against what rubygems.org has released.
# The project assumes the latest RubyGems and Bundler, and a cached image keeps
# whatever its build fetched, so the suite says when it has fallen behind.
# `rake spec:teardown spec:build` brings it level, unless a build that failed
# part way, or an untagged one made before builds were labelled, left the layer
# that fetched them cached: a plain rebuild reuses it.
module LatestToolchain
  REPORT = <<~'SH'.freeze
    released() { gem search --remote --exact "$1" | sed -n "s/^$1 (\(.*\))$/\1/p"; }
    compare() {
      if [ -z "$3" ]; then
        echo "$1 release unknown: no version in rubygems.org's reply"
        return
      fi
      echo "$1 $2 installed and $3 released"
      [ "$2" = "$3" ] && echo "$1 is the latest release"
    }
    compare RubyGems "$(gem -v)" "$(released rubygems-update)"
    compare Bundler "$(bundle -v)" "$(released bundler)"
    true
  SH

  # A gem source nothing listens on, standing in for a machine offline.
  UNREACHABLE = "printf ':sources:\\n- http://127.0.0.1:9/\\n' > /root/.gemrc\n".freeze

  def toolchain_report(setup = "")
    podman_run(setup + REPORT)
  end
end

RSpec.configure do |config|
  config.include LatestToolchain, :integration
end
