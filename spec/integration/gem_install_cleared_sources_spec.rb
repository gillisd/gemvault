RSpec.describe "gem install --clear-sources --source /path/to/vault.gemv mygem", :integration do
  subject(:install) { cleared_install(vault, command) }

  let(:command) { ClearedSourcesScenarios::INSTALL }

  let(:vault) { ClearedSourcesScenarios.plain_vault }

  it "installs the gem" do
    expect(install).to succeed_showing("Successfully installed mygem-1.0.0", "1 gem installed")
  end

  it "makes the gem loadable" do
    expect(install).to succeed_showing("loaded mygem 1.0.0")
  end

  context "when the configured source offers a newer version of the gem" do
    it "installs the version the vault holds" do
      expect(install)
        .to succeed_showing("configured source offers mygem (2.0.0)", "Successfully installed mygem-1.0.0")
        .without("Successfully installed mygem-2.0.0")
    end
  end

  context "when the vault holds several versions of the gem" do
    let(:vault) { ClearedSourcesScenarios.versioned_vault }

    it "installs the newest version the vault holds" do
      expect(install).to succeed_showing("Successfully installed mygem-1.5.0", "loaded mygem 1.5.0")
    end
  end

  context "when the vault is named by a path relative to the working directory" do
    let(:command) { ClearedSourcesScenarios::RELATIVE_INSTALL }

    it "installs the version the vault holds" do
      expect(install).to succeed_showing("Successfully installed mygem-1.0.0", "loaded mygem 1.0.0")
    end
  end

  context "when the vault is named by a file URI" do
    let(:command) { ClearedSourcesScenarios::FILE_URI_INSTALL }

    it "installs the version the vault holds" do
      expect(install).to succeed_showing("Successfully installed mygem-1.0.0", "loaded mygem 1.0.0")
    end
  end

  context "when the gem depends on another gem the vault holds" do
    let(:vault) { ClearedSourcesScenarios.complete_vault }

    it "installs the dependency" do
      expect(install).to succeed_showing("Successfully installed mydep-1.0.0", "2 gems installed")
    end

    it "makes the gem loadable" do
      expect(install).to succeed_showing("loaded mygem 1.0.0")
    end

    context "when the configured source offers a newer version of the dependency" do
      it "installs the version the vault holds" do
        expect(install)
          .to succeed_showing("configured source offers mydep (2.0.0)", "Successfully installed mydep-1.0.0")
          .without("Successfully installed mydep-2.0.0")
      end
    end
  end

  context "when the gem depends on a gem only the configured source offers" do
    let(:vault) { ClearedSourcesScenarios.incomplete_vault }

    it "names the dependency it could not find" do
      expect(install).to fail_showing("depends on mydep >= 0 which could not be found in any repository")
    end

    it "installs nothing" do
      expect(install).to fail_showing("configured source offers mydep (2.0.0)").without("Successfully installed")
    end
  end

  context "when only the configured source offers the gem" do
    let(:vault) { ClearedSourcesScenarios.unrelated_vault }

    it "names the gem it could not find" do
      expect(install).to fail_showing("Could not find a valid gem 'mygem'")
    end

    it "installs nothing" do
      expect(install).to fail_showing("configured source offers mygem (2.0.0)").without("Successfully installed")
    end
  end

  context "without a vault at the path" do
    let(:vault) { ClearedSourcesScenarios.absent_vault }

    it "names the vault it could not find" do
      expect(install).to fail_showing("Vault not found: /path/to/vault.gemv")
    end
  end
end
