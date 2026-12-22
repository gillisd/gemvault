require "open3"

# Runs a command as a subprocess, with no shell in between. Injected into
# ContainerImage so its retry behaviour can be specified without podman.
class Shell
  # True when the command succeeded, false when it ran and failed, and nil when
  # it could not be executed at all -- `system`'s own answer, so a caller can
  # tell a missing program from a broken one.
  def run(*command, silent: false)
    system(*command, **redirects(silent))
  end

  def capture(*command)
    Open3.capture2(*command).first
  end

  private

  def redirects(silent)
    return {} unless silent

    { out: File::NULL, err: File::NULL }
  end
end
