RSpec.describe "gem install with vault source", :integration do
  it "makes the gem loadable" do
    expect(install_and_require_gem).to succeed_showing("loaded 1.0.0")
  end

  context "with verbose output" do
    it "says it loads the vault's specs" do
      expect(verbose_install).to succeed_showing(GemInstall::LOADING_SPECS_MESSAGE)
    end

    it "extracts the gem out of the vault" do
      expect(verbose_install).to succeed_showing("Extracting vault_verbose-1.0.0.gem from vault at")
    end
  end

  it "accepts a file URI as the source" do
    expect(run_gem_install(gem_name: "vault_fileuri", vault_flags: "--source file://$WORKDIR/test.gemv",
                           assertions: "true"))
      .to succeed_showing(/installed vault_fileuri/i)
  end

  it "accepts a vault URI with an absolute path" do
    expect(run_gem_install(gem_name: "vault_uri_abs", vault_flags: "--source vault://$WORKDIR/test.gemv",
                           assertions: "true"))
      .to succeed_showing(/installed vault_uri_abs/i)
  end

  context "when the vault's only version carries a non-numeric suffix" do
    context "with prereleases allowed" do
      it "installs it as a prerelease" do
        expect(run_gem_install(gem_name: "suffix_gem", version: "0.2.1.patch1",
                               vault_flags: "--pre --source $WORKDIR/test.gemv", assertions: "true"))
          .to succeed_showing(GemInstall::INSTALLED_SUFFIXED_VERSION)
      end
    end
  end
end
