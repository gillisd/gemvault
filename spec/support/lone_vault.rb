# A vault at the path the scenario's command names, holding the only copies
# of its gems on the machine. The fixture's build directory goes once the
# vault is made: `gem install` takes a matching .gem file from the working
# directory ahead of any source, so a scenario run from that directory
# installs the file beside it and proves nothing about the vault.
module LoneVault
  PATH = "/path/to/vault.gemv".freeze

  def self.holding(gems, dependencies: {}, files: {})
    <<~SH
      #{FixtureScript.preamble(gems: gems, files: files, dependencies: dependencies)}
      mkdir -p #{File.dirname(PATH)}
      mv $WORKDIR/test.gemv #{PATH}
      cd /
      rm -rf $WORKDIR
    SH
  end

  def self.absent
    "rm -f #{PATH}\n"
  end
end
