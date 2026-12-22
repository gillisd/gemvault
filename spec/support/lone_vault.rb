# A vault at the path the scenario's command names, holding the only copies
# of its gems on the machine: the fixture's build directory goes once the
# vault is made.
module LoneVault
  PATH = "/path/to/vault.gemv".freeze

  def self.holding(gems, dependencies: {}, files: {})
    <<~SH
      #{FixtureScript.preamble(gems: gems, files: files, dependencies: dependencies)}
      mkdir -p #{File.dirname(PATH)}
      mv $WORKDIR/test.gemv #{PATH}
      rm -rf $WORKDIR
    SH
  end

  def self.absent
    "rm -f #{PATH}\n"
  end
end
