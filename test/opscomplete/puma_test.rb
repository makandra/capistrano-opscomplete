require_relative '../test_helper'

class PumaTest < TaskTest
  def setup
    super
    server 'app1', roles: %w[app web]
    server 'worker1', roles: %w[sidekiq]
  end

  def test_restart_runs_on_all_servers
    run_task('opscomplete:puma:restart')

    assert_equal %w[app1 worker1], hosts_running('puma_restart')
  end

  def test_reload_runs_on_the_puma_roles
    set :puma_roles, :web

    run_task('opscomplete:puma:reload')

    assert_equal ['app1'], hosts_running('puma_reload')
  end
end
