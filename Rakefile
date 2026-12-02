require 'rubocop/rake_task'
require 'bundler/gem_tasks'
require 'rake/testtask'

RuboCop::RakeTask.new(:rubocop)

Rake::TestTask.new(:test) do |task|
  task.pattern = 'test/**/*_test.rb'
  task.warning = false
end

task default: %i[test rubocop]
