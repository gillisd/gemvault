# The gem source a machine consults before any flag on the command line has a
# say: the local index standing in for rubygems.org, named in the gemrc and
# offering fixture gems of its own. A scenario that turns on which source an
# install drew from puts the same gems on offer here at another version.
module ConfiguredSource
  # Opens a script. The gems are built in a subshell with a work directory of
  # their own, so neither that directory nor the shell's position leaks into
  # the fixture vault's preamble, and they land beside the tree's gems before
  # the index is generated from them.
  def self.offering(gems)
    <<~SH
      set -e
      (
      export WORKDIR=$(mktemp -d)
      #{FixtureScript.gem_builds(gems: gems, files: {}, dependencies: {})}
      mkdir -p /work/src
      cp $WORKDIR/gems/*/*.gem /work/src/
      )
      #{GemIndex.serve_preamble}
      #{GemIndex.gemrc_pointing_at_index}
    SH
  end

  # What the source lists for a gem, labelled in the scenario's output so an
  # example can show the offer an install passed over.
  def self.listing(name)
    %(echo "configured source offers $(gem search --remote --exact #{name})"\n)
  end
end
