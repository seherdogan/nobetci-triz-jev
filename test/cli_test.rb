# frozen_string_literal: true

require_relative "test_helper"

class CLITest < Minitest::Test
  def run_cli(argv, input: "", root: Nobetci::CLI::ROOT, &answer)
    output = StringIO.new
    factory = answer ? -> { FakeClient.new(&answer) } : -> { Nobetci::DecisionClient.from_env({}) }
    ui = Nobetci::UI.new(input: StringIO.new(input), output:, color: false)
    [Nobetci::CLI.new(ui:, client_factory: factory, root:).run(argv), output.string]
  end

  def with_readme
    Dir.mktmpdir do |root|
      FileUtils.mkdir(File.join(root, "olcum"))
      path = File.join(root, "README.md")
      File.write(path, "<!-- olcum:basla -->\neski\n<!-- olcum:bitti -->\n")
      yield root, path
    end
  end

  def test_night_shows_latency_and_comparison
    code, text = run_cli([]) { { "cagri" => 0.9 } }

    assert_equal 0, code
    assert_includes text, "120 ms"
    assert_includes text, "Öncesi: her alarm çağrı"
  end

  def test_missing_key_stops_instead_of_guessing
    code, text = run_cli(["oyna"], input: "1\n")

    assert_equal 1, code
    assert_includes text, "OPENROUTER_API_KEY"
    refute_includes text, "Doğrusu"
  end

  def test_ask_reports_none_without_inventing
    code, text = run_cli(%w[sor merhaba]) { { "hicbiri" => 0.8, "sustur" => 0.2 } }

    assert_equal 0, code
    assert_includes text, "Karar yok"
    assert_includes text, "Karar süresi: 120 ms"
    assert_equal 1, run_cli(["sor"]) { {} }.first
  end

  def test_game_round_prints_score_card
    code, text = run_cli(["oyna"], input: "#{"1\n" * 6}h\n") { { "sustur" => 0.9 } }

    assert_equal 0, code
    assert_includes text, "KARNE"
    assert_includes text, "Kararın"
  end

  def test_measure_writes_readme_and_json
    with_readme do |root, path|
      code, = run_cli(["olc", "--yaz"], root:) { { "cagri" => 0.9 } }

      assert_equal 0, code
      assert_includes File.read(path, encoding: "UTF-8"), "Model: `sahte`"
      assert_equal 4, JSON.parse(File.read(File.join(root, "olcum", "sonuc.json"), encoding: "UTF-8")).fetch("politikalar").size
    end
  end

  def test_failed_measurement_is_not_written
    with_readme do |root, path|
      code, text = run_cli(["olc", "--yaz"], root:) { raise Nobetci::DecisionClient::Error, "kapalı" }

      assert_equal 1, code
      assert_includes text, "Ölçüm geçersiz"
      assert_includes File.read(path), "eski"
    end
  end

  def test_bad_arguments
    assert_equal 1, run_cli(["--yanlis"]).first
    assert_equal 1, run_cli(["olc", "--kosu", "2"]).first
    assert_equal 1, run_cli(["bilinmeyen"]).first
  end
end
