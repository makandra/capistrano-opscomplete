require_relative '../test_helper'

class RubyTest < TaskTest
  def setup
    super
    server 'app1', roles: %w[app]
    set :opscomplete_ruby_version, '3.4.1'
    stub_command(/\Aruby_update_management_tool managed\z/, exit_status: 1)
    stub_command(/\Aruby_installed_gem /, exit_status: 1)
  end

  def test_check_passes_when_the_version_is_set
    stub_command(/\Aruby_get_current_version\z/, stdout: "3.4.1\n")

    run_task('opscomplete:ruby:check')
  end

  def test_check_fails_when_the_version_differs
    stub_command(/\Aruby_get_current_version\z/, stdout: "3.3.0\n")

    error = assert_raises(SSHKit::Runner::ExecuteError) { run_task('opscomplete:ruby:check') }

    assert_match(/Ruby version is not set/, error.message)
  end

  def test_ensure_installs_and_sets_a_missing_version
    stub_command(/\Aruby_installable_versions\z/, stdout: "3.3.0\n3.4.1\n")
    stub_command(/\Aruby_get_current_version\z/, stdout: "3.3.0\n")

    run_task('opscomplete:ruby:ensure')

    commands = commands_on('app1')
    assert_includes commands, "ruby_install_version '3.4.1'"
    assert_includes commands, "ruby_set_version '3.4.1'"
    assert_includes commands, 'ruby_install_gem geordi'
    assert_includes commands, 'ruby_update_management_tool rehash'
  end

  def test_install_bundler_installs_the_configured_version
    set :bundler_version, '2.5.0'

    run_task('opscomplete:ruby:install_bundler')

    assert_includes commands_on('app1'), "ruby_install_gem bundler --version '2.5.0' --force"
  end

  def test_install_bundler_skips_an_installed_version
    set :bundler_version, '2.5.0'
    stub_command(/\Aruby_installed_gem bundler /)

    run_task('opscomplete:ruby:install_bundler')

    refute(commands_on('app1').any? { |command| command.start_with?('ruby_install_gem') })
  end
end
