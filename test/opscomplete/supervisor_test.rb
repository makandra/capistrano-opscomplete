require_relative '../test_helper'

class SupervisorTest < TaskTest
  def setup
    super
    server 'app1', roles: %w[app web]
    server 'app2', roles: %w[app web sidekiq], procfile: 'Procfile.sidekiq'
    server 'db1', roles: %w[db]
  end

  def test_gen_config_runs_on_app_servers_with_their_procfile
    run_task('opscomplete:supervisor:gen_config')

    assert_equal ['supervisor_gen_config '], commands_on('app1')
    assert_equal ['supervisor_gen_config Procfile.sidekiq'], commands_on('app2')
    assert_empty commands_on('db1')
    assert_equal [release_path], commands.map(&:directory).uniq
  end

  def test_gen_config_runs_on_the_procfile_role
    set :procfile_role, :sidekiq

    run_task('opscomplete:supervisor:gen_config')

    assert_equal ['app2'], commands.map(&:host)
  end

  def test_disable_runs_on_servers_outside_the_procfile_role
    run_task('opscomplete:supervisor:disable')

    assert_equal ['db1'], hosts_running('supervisor_disable')
  end

  def test_disable_with_custom_procfile_role
    set :procfile_role, :sidekiq

    run_task('opscomplete:supervisor:disable')

    assert_equal %w[app1 db1], hosts_running('supervisor_disable')
  end

  def test_restart_procs_runs_on_the_procfile_role
    run_task('opscomplete:supervisor:restart_procs')

    assert_equal %w[app1 app2], hosts_running('supervisor_restart_procs')
  end

  def test_stop_procs_runs_on_the_procfile_role
    run_task('opscomplete:supervisor:stop_procs')

    assert_equal %w[app1 app2], hosts_running('supervisor_stop_procs')
  end

  def test_signal_procs_sends_the_signal_to_all_programs
    run_task('opscomplete:supervisor:signal_procs', 'USR1')

    assert_equal %w[app1 app2], hosts_running('supervisor_signal_procs USR1')
  end

  def test_signal_procs_sends_the_signal_to_one_program
    run_task('opscomplete:supervisor:signal_procs', 'TSTP', 'sidekiq')

    assert_equal %w[app1 app2], hosts_running('supervisor_signal_procs TSTP sidekiq')
  end
end
