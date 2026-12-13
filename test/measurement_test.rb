# frozen_string_literal: true

require_relative "test_helper"

class MeasurementTest < Minitest::Test
  include Builders
  N = Nobetci

  def test_metrics_count_noise_missed_and_delay
    night = shift(scenario(id: "a", steps: [[0, "warning"], [8, "critical"]]),
                  scenario(id: "b", steps: [[20, "warning"]]),
                  scenario(id: "c", truth: "sustur", steps: [[100, "critical"]]))
    metrics = N::Simulator.run(night, N::Policies::CriticalOnly.new)

    assert_equal [2, 1, 2], [metrics.pages, metrics.noise_pages, metrics.real_count]
    assert_equal ["b"], metrics.missed
    assert_equal [8], metrics.delays
    assert_in_delta 50.0, metrics.missed_percent
    assert_equal 380, metrics.longest_quiet
  end

  def test_same_seed_gives_same_night_with_real_and_noise
    scenarios = N::Scenario.load_all
    first, second = Array.new(2) { N::Shift.generate(seed: 3, scenarios:) }

    assert_equal first, second
    assert_includes 3..5, first.real_scenarios.size
    assert_equal first.alarms.map(&:minute).sort, first.alarms.map(&:minute)
  end

  def test_scenario_data_is_consistent
    scenarios = N::Scenario.load_all

    assert_equal scenarios.size, scenarios.map { |item| [item.service, item.check] }.uniq.size
    assert_empty scenarios.map(&:truth).uniq - %w[cagri bilet sustur]
    assert_operator scenarios.reject(&:real?).size, :>=, 14
  end

  def test_benchmark_requires_five_runs
    assert_raises(ArgumentError) { N::Benchmark.new(seeds: [1, 2, 3, 4]) }
  end

  def test_benchmark_without_jev_says_not_measured
    benchmark = N::Benchmark.new(seeds: (1..5).to_a).run

    assert_equal 4, benchmark.table_rows.size
    assert_equal ["ölçülmedi"], benchmark.table_rows.last.drop(1).uniq
  end

  def test_benchmark_with_perfect_model_removes_noise_without_missing
    benchmark = N::Benchmark.new(seeds: (1..5).to_a, triage: oracle, model: "sahte").run
    runs = benchmark.rows.last.runs

    assert_equal 0, runs.sum(&:noise_pages)
    assert_equal 0, runs.sum { |run| run.missed.size }
    assert_equal 0, benchmark.errors
    assert_includes benchmark.markdown, "`sahte`"
  end

  def test_readme_update_replaces_only_the_block
    text = "üst\n<!-- olcum:basla -->\neski\n<!-- olcum:bitti -->\nalt"

    assert_equal "üst\n<!-- olcum:basla -->\nyeni \\1\n<!-- olcum:bitti -->\nalt",
                 N::Benchmark.update_readme(text, "yeni \\1\n")
    assert_raises(ArgumentError) { N::Benchmark.update_readme("işaret yok", "x") }
  end

  private

  def oracle
    services = N::Scenario.load_all.to_h { |item| ["Servis: #{item.service}\nKontrol: #{item.check}\n", item.truth] }
    triage { |state| { services.find { |head, _| state.start_with?(head) }.last => 1.0 } }
  end
end
