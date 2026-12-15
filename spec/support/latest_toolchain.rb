# What the integration image runs, set against what rubygems.org has released.
# The project assumes the latest RubyGems and Bundler, and a cached image goes
# on running whatever was newest the day it was built, so the suite says when
# it has fallen behind. `rake spec:teardown spec:build` brings it level.
module LatestToolchain
  REPORT = <<~'SH'.freeze
    released() { gem search --remote --exact "$1" | sed -n "s/^$1 (\(.*\))$/\1/p"; }
    echo "RubyGems $(gem -v) installed and $(released rubygems-update) released"
    [ "$(gem -v)" = "$(released rubygems-update)" ] && echo "RubyGems is the latest release"
    echo "Bundler $(bundle -v) installed and $(released bundler) released"
    [ "$(bundle -v)" = "$(released bundler)" ] && echo "Bundler is the latest release"
    true
  SH

  def toolchain_report
    podman_run(REPORT)
  end
end

RSpec.configure do |config|
  config.include LatestToolchain, :integration
end
