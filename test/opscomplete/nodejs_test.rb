require_relative '../test_helper'

class NodejsTest < TaskTest
  def setup
    super
    server 'app1', roles: %w[app]
    stub_command(/\A\[ -f \$\{HOME\}\/.nodejs_managed_by_makandra \]\z/, exit_status: 1)
    stub_command(/\Anodejs_get_version /, stdout: "v20.1.0\n")
  end

  def test_ensure_keeps_an_installed_version
    stub_command(/\Anodejs_installed_versions\z/, stdout: "v18.0.0\nv20.1.0\n")

    run_task('opscomplete:nodejs:ensure')

    commands = commands_on('app1')
    assert_includes commands, 'nodejs_update_management_tool'
    assert_includes commands, "nodejs_set_version '20.1.0'"
    refute(commands.any? { |command| command.start_with?('nodejs_install_version') })
  end

  def test_ensure_installs_a_missing_version
    stub_command(/\Anodejs_installable_versions\z/, stdout: "v20.0.0\nv20.1.0\n")

    run_task('opscomplete:nodejs:ensure')

    assert_includes commands_on('app1'), "nodejs_install_version '20.1.0'"
  end

  def test_ensure_fails_for_a_version_that_is_not_installable
    error = assert_raises(SSHKit::Runner::ExecuteError) { run_task('opscomplete:nodejs:ensure') }

    assert_match(/Node.js version: 20.1.0 is not installable/, error.message)
  end

  def test_ensure_installs_corepack_if_configured
    set :opscomplete_corepack_version, '0.34.3'
    stub_command(/\Anodejs_installed_versions\z/, stdout: "v20.1.0\n")

    run_task('opscomplete:nodejs:ensure')

    assert_includes commands_on('app1'), "nodejs_install_corepack_version '0.34.3'"
  end
end
