require_relative "shell"
require_relative "podman"

# The cached podman image the integration specs run inside: building it,
# checking for it, and tearing it down. ContainerHelper owns running containers
# from it; this owns the image itself.
class ContainerImage
  # Building this image pulls a base image over the network and starts a
  # container to run the Dockerfile's layers, so it fails for reasons that have
  # nothing to do with gemvault. On 2026-07-29 a runner's crun refused to create
  # the container for the `dnf install` layer ("unknown version specified"),
  # reddening both integration jobs on two consecutive runs; the identical
  # commit then built cleanly on rerun with the same runner image, the same
  # podman and the same base-image digest.
  #
  # Nothing in the exit status distinguishes that from a real Dockerfile error,
  # so every failure is retried and every retry is announced. A genuinely broken
  # Dockerfile still fails the build -- it just takes ATTEMPTS tries to say so,
  # and such a failure is fast because it never reaches the network.
  ATTEMPTS = 3

  class Error < StandardError; end

  def initialize(name:, root:, digest:, shell: Shell.new, log: $stdout)
    @name = name
    @root = root
    @digest = digest
    @shell = shell
    @log = log
  end

  def exists?
    @shell.run(*Podman.command("image", "exists", @name), silent: true)
  end

  def build
    1.upto(ATTEMPTS) { |attempt| return true if built_on_attempt?(attempt) }

    raise Error, "podman build of #{@name} failed after #{ATTEMPTS} attempts"
  end

  # What `rake spec:setup` wants: the image present, without paying to rebuild
  # one that already is.
  def ensure_built
    build unless exists?
  end

  # Idempotent so that `rake clobber` and a teardown of a tree that never built
  # the image both stay quiet, as does one on a machine without podman. A
  # podman that is installed but cannot list its images (a stopped podman
  # machine, a broken containers.conf) still holds them, so the teardown says
  # it left them rather than pass for done; and a build that survives the
  # removal is an error, not a silent leftover.
  def destroy
    case podman_state
    when :missing then nil
    when :unreachable then @log.puts(unreachable_notice)
    else remove_everything
    end
  end

  private

  def remove_everything
    builds = untagged_builds
    remove_containers(builds)
    remove_tagged_build if exists?
    remove_untagged_builds(builds)
    confirm_removed
  end

  # `image ls` answers nil when podman is not installed and false when it is
  # but cannot reach its storage.
  def podman_state
    case @shell.run(*Podman.command("image", "ls", "--quiet"), silent: true)
    when nil then :missing
    when false then :unreachable
    else :ready
    end
  end

  def unreachable_notice
    "podman cannot reach its images; left #{@name} and its earlier builds in place"
  end

  def remove_tagged_build
    @shell.run(*Podman.command("rmi", @name)) || raise(Error, "podman rmi of #{@name} failed")
  end

  # A rebuild moves the tag to the new image and leaves the one it replaced
  # untagged, and podman keeps every layer an untagged image stands on. One
  # such build left behind keeps the `gem update --system` layer in the cache,
  # so the build after a teardown reuses a RubyGems and Bundler of whatever age
  # that layer is instead of fetching the newest -- and fetching the newest is
  # why the image is torn down when latest_toolchain_spec.rb says it is behind.
  # Removing a build by id takes its cached layers with it. A build a container
  # still uses cannot be removed, which is why the containers go first.
  def remove_untagged_builds(builds)
    return if builds.empty?

    @shell.run(*Podman.command("rmi", *builds)) ||
      raise(Error, "podman rmi of untagged #{@name} builds failed")
  end

  def confirm_removed
    leftovers = untagged_builds
    return if leftovers.empty?

    raise Error, "podman left builds of #{@name} in place: #{leftovers.join(" ")}"
  end

  # The builds a rebuild left untagged, by image id. An image built FROM this
  # one inherits its label, tagged or not, so a labelled image counts only when
  # applying that label was the last step of its build.
  def untagged_builds
    @shell.capture(*Podman.command("images", "--quiet", "--filter", "label=#{label}", "--filter", "dangling=true"))
          .split
          .select { |id| own_build?(id) }
  end

  def own_build?(id)
    newest_step = @shell.capture(*Podman.command("history", "--no-trunc", "--format", "{{.CreatedBy}}", id)).lines.first
    newest_step.to_s.match?(/LABEL.*built-as.*#{Regexp.escape(@name)}/)
  end

  # What every finished build of this image carries, so that one which has
  # lost the tag to a later build can still be found. A build that failed part
  # way has no final image to carry it, and its cached layers stay behind.
  def label
    "built-as=#{@name}"
  end

  def built_on_attempt?(attempt)
    command = build_command
    @log.puts command.join(" ")
    return true if @shell.run(*command)

    @log.puts "#{@name} build attempt #{attempt} of #{ATTEMPTS} failed; retrying" unless attempt == ATTEMPTS
    false
  end

  # The digest goes in as a build arg because Dockerfile.test reads the tree
  # through a bind mount, whose contents podman does not fold into its layer
  # cache key. It is what makes a build notice that the source changed.
  def build_command
    Podman.command("build", "--network=host", "-v", "#{@root}:/src:ro,z",
                   "--build-arg", "SOURCE_DIGEST=#{@digest}", "--label", label,
                   "-t", @name, "-f", "Dockerfile.test", ".")
  end

  # A container carries its image's labels, but so does every image built FROM
  # this one, so containers are found by what they were made from: the tagged
  # image and each untagged build.
  def remove_containers(builds)
    ancestors = (exists? ? [@name] : []) + builds
    return if ancestors.empty?

    strays = @shell.capture(*Podman.command("ps", "-aq", *ancestors.flat_map { |id| ["--filter", "ancestor=#{id}"] }))
                   .split
    return if strays.empty?

    @shell.run(*Podman.command("rm", "-f", *strays)) ||
      raise(Error, "podman rm of #{@name} containers failed")
  end
end
