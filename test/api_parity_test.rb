# frozen_string_literal: true

require 'shellwords'
require_relative 'cli_test'

class APIParityTest < Buzzsprout::Test
  def test_team_commands_refuse_oauth_logins_before_calling_the_api
    with_config do
      Buzzsprout::Config.save(auth_method: 'oauth', oauth: { access_token: 'bzsp_oat_x' }, default_podcast_id: 10)
      status, _, err = run_cli(%w[team list 10])
      assert_equal 1, status
      assert_match(/login --api-token/, err)
    end
  end

  def test_team_help_says_an_api_token_is_needed
    status, out, = run_cli(%w[team --help])
    assert_equal 0, status
    assert_match(/API token login/, out)
    assert_match(/paid plan/, out)
  end

  def test_listings_submit_rejects_a_directory_name
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(:default => { status: 500, body: 'should not be called' })
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        status, _, err = run_cli(%w[listings submit Spotify])
        assert_equal 1, status
        assert_match(/can't choose directories/, err)
        assert_empty api.requests

        [
          [%w[submit --name=Spotify], '--name'],
          [%w[submit-all --body {}], '--body'],
          [%w[submit_all --file x.json], '--file'],
          [%w[submit --private], '--private']
        ].each do |args, flag|
          status, _, err = run_cli(['listings', *args])
          assert_equal 1, status, args.join(' ')
          assert_match(/Remove #{flag}/, err)
        end
        assert_empty api.requests
      ensure
        api.shutdown
      end
    end
  end

  def test_listings_submit_keeps_podcast_selection_and_dry_run
    dry_run_config do
      status, _, err = run_cli(%w[listings submit-all 20 --dry-run])
      assert_equal 0, status, err
      assert_match(%r{POST .*/20/listings/submit_all}, err)

      status, _, err = run_cli(%w[listings submit --podcast 30 --dry-run])
      assert_equal 0, status, err
      assert_match(%r{/30/listings/submit_all}, err)
    end
  end

  def test_episode_writes_warn_or_refuse_ignored_fields
    dry_run_config do |dir|
      status, _, err = run_cli(%w[episodes update 10 7 --bio Hello --dry-run])
      assert_equal 1, status
      assert_match(/ignores bio on episodes/, err)
      assert_match(/Nothing to update/, err)
      refute_match(/PATCH/, err)

      status, _, err = run_cli(['episodes', 'update', '10', '7', '--body', '{"premium":true,"summary":"S","audio_file":"signed-blob-id"}', '--dry-run'])
      assert_equal 0, status, err
      refute_match(/Warning/, err)

      cover = File.join(dir, 'cover.jpg')
      File.binwrite(cover, 'jpg')
      status, _, err = run_cli(['episodes', 'update', '10', '7', '--artwork-file', cover, '--dry-run'])
      assert_equal 0, status, err

      status, _, err = run_cli(%w[episodes create 10 --title T --bio Hello --dry-run])
      assert_equal 0, status, err
      assert_match(/ignores bio on episodes/, err)
    end
  end

  def test_podcast_artwork_url_and_ignored_fields
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(['PATCH', '/api/podcasts/10'] => { status: 200, body: { id: 10, title: 'Show' } })
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        status, out, err = run_cli(%w[podcasts update 10 --artwork https://example.com/a.jpg])
        assert_equal 1, status
        assert_match(/ignores artwork.*--artwork-url/, err)
        assert_match(/Nothing to update/, err)
        refute_match(/Updated podcast/, out)
        assert_empty api.requests

        status, _, err = run_cli(%w[podcasts update 10 --artwork-url https://example.com/a.jpg])
        assert_equal 0, status, err
        assert_equal({ 'artwork_url' => 'https://example.com/a.jpg' }, JSON.parse(api.requests.last[:body]))
      ensure
        api.shutdown
      end
    end
  end

  def test_brand_affiliation_file_is_sent_as_multipart_artwork
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(
        ['POST', '/api/10/brand_affiliations'] => { status: 201, body: { id: 5, artwork_url: 'https://example.com/a.png' } },
        ['GET', '/api/10/brand_affiliations/5'] => { status: 200, body: { id: 5, artwork_url: 'https://example.com/old.png' } },
        ['PATCH', '/api/10/brand_affiliations/5'] => { status: 200, body: { id: 5, artwork_url: 'https://example.com/a.png' } }
      )
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        Dir.mktmpdir do |dir|
          file = File.join(dir, 'logo.png')
          File.binwrite(file, 'p' * 200)
          status, _, err = run_cli(['brand-affiliations', 'create', '10', '--headline', 'Acme', '--file', file])
          assert_equal 0, status, err
          status, _, err = run_cli(['brand-affiliations', 'update', '10', '5', '--file', file])
          assert_equal 0, status, err
          refute_match(/did not attach the artwork/, err)
        end
        api.requests.reject { |request| request[:method] == 'GET' }.each do |request|
          assert_match(%r{multipart/form-data}, request[:content_type])
          assert_includes request[:body], 'name="artwork"; filename="logo.png"'
          assert_includes request[:body], 'Content-Type: image/png'
        end
        assert_includes api.requests.first[:body], "name=\"headline\"\r\n\r\nAcme"
      ensure
        api.shutdown
      end
    end
  end

  def test_episode_artwork_and_video_thumbnail_files
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(
        ['POST', '/api/10/episodes'] => { status: 201, body: { id: 7, title: 'Pilot' } },
        ['PATCH', '/api/10/episodes/7'] => { status: 200, body: { id: 7 } }
      )
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        Dir.mktmpdir do |dir|
          cover = File.join(dir, 'cover.jpg')
          poster = File.join(dir, 'poster.webp')
          File.binwrite(cover, 'jpg')
          File.binwrite(poster, 'webp')
          status, _, err = run_cli(['episodes', 'create', '10', '--title', 'Pilot', '--artwork-file', cover,
                                    '--video-thumbnail-file', poster])
          assert_equal 0, status, err
          status, _, err = run_cli(['episodes', 'update', '10', '7', '--artwork-file', cover])
          assert_equal 0, status, err
        end
        create, update = api.requests
        assert_includes create[:body], 'name="artwork_file"; filename="cover.jpg"'
        assert_includes create[:body], 'name="video_thumbnail_file"; filename="poster.webp"'
        assert_includes create[:body], 'Content-Type: image/webp'
        assert_includes create[:body], "name=\"title\"\r\n\r\nPilot"
        assert_includes update[:body], 'name="artwork_file"; filename="cover.jpg"'
      ensure
        api.shutdown
      end
    end
  end

  def test_help_examples
    _, out, = run_cli(%w[soundbites --help])
    assert_includes out, '--start-time 60'
    _, out, = run_cli(%w[downloads --help])
    assert_match(/this computer's date/, out)
  end

  HELP_EXAMPLE_FILES = %w[cover.jpg poster.jpg headshot.jpg headshot.png logo.png show.srt episode.m4a].freeze
  NON_API_COMMANDS = %w[login logout skills update status whoami auth init].freeze

  def test_every_help_example_runs_as_a_dry_run
    examples = Buzzsprout::CLI::ROUTES.values.uniq.flat_map do |klass|
      klass.const_defined?(:HELP_PAGE) ? Array(klass::HELP_PAGE[:examples]) : []
    end
    examples = examples.map { |line| Shellwords.split(line).drop(1) }
                       .reject { |argv| NON_API_COMMANDS.include?(argv.first) }
    refute_empty examples
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      Dir.mktmpdir do |dir|
        HELP_EXAMPLE_FILES.each { |name| File.binwrite(File.join(dir, name), 'x' * 200) }
        Dir.chdir(dir) do
          examples.each do |argv|
            status, _, err = run_cli(argv + ['--dry-run'])
            assert_equal 0, status, "buzzsprout #{argv.join(' ')} failed: #{err}"
            next if argv[1] == 'use' # saves the default podcast locally; no request

            assert_match(/\[dry-run\]/, err, "buzzsprout #{argv.join(' ')} sent no request")
          end
        end
      end
    end
  end

  def dry_run_config
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      Dir.mktmpdir { |dir| yield dir }
    end
  end

  def test_publish_refuses_episode_file_flags
    dry_run_config do |dir|
      cover = File.join(dir, 'cover.jpg')
      File.binwrite(cover, 'jpg')
      %w[publish unpublish show].each do |verb|
        status, _, err = run_cli(['episodes', verb, '10', '7', '--artwork-file', cover, '--dry-run'])
        assert_equal 1, status
        assert_match(/works only with episodes create and update/, err)
        refute_match(/dry-run/, err)
      end
      _, out, = run_cli(%w[help])
      assert_includes out, 'episodes publish|unpublish <podcast_id> <episode_id>'
      refute_match(/publish.*\n.*--artwork-file/, out)
    end
  end

  def test_commands_that_ignore_file_flags_refuse_them
    dry_run_config do |dir|
      cover = File.join(dir, 'cover.jpg')
      File.binwrite(cover, 'jpg')
      status, _, err = run_cli(['podcasts', 'update', '10', '--title', 'X', '--artwork-file', cover, '--dry-run'])
      assert_equal 1, status
      assert_match(/--artwork-file works only with episodes create and update\. Podcasts take --artwork-url URL/, err)

      status, _, err = run_cli(['brand-affiliations', 'update', '10', '5', '--headline', 'H', '--video-thumbnail-file', cover, '--dry-run'])
      assert_equal 1, status
      assert_match(/Use --file PATH for brand affiliation artwork/, err)

      status, _, err = run_cli(['contributors', 'list', '10', '--artwork-file', cover, '--dry-run'])
      assert_equal 1, status
      assert_match(/only with episodes create and update/, err)
    end
  end

  def test_string_artwork_is_refused_for_episodes_and_brand_affiliations
    dry_run_config do
      status, _, err = run_cli(%w[episodes update 10 7 --artwork https://x.test/y.jpg --dry-run])
      assert_equal 1, status
      assert_match(/Use --artwork-url URL or --artwork-file PATH/, err)

      status, _, err = run_cli(%w[episodes publish 10 7 --artwork https://x.test/y.jpg --dry-run])
      assert_equal 1, status
      assert_match(/Use --artwork-url URL/, err)

      status, _, err = run_cli(%w[brand-affiliations create 10 --headline H --artwork https://x.test/y.jpg --dry-run])
      assert_equal 1, status
      assert_match(/Use --file PATH for brand affiliation artwork/, err)

      status, _, err = run_cli(%w[soundbites create 10 7 --artwork square --dry-run])
      assert_equal 0, status, err
    end
  end

  def test_brand_affiliation_artwork_size_is_checked_before_sending
    dry_run_config do |dir|
      small = File.join(dir, 'small.png')
      File.binwrite(small, 'p' * 99)
      status, _, err = run_cli(['brand-affiliations', 'create', '10', '--headline', 'H', '--file', small, '--dry-run'])
      assert_equal 1, status
      assert_match(/Artwork must be 100 bytes to 15 MB/, err)

      File.binwrite(small, 'p' * 100)
      status, _, err = run_cli(['brand-affiliations', 'create', '10', '--headline', 'H', '--file', small, '--dry-run'])
      assert_equal 0, status, err
    end
  end

  def test_brand_affiliation_warns_when_artwork_was_not_attached
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(['POST', '/api/10/brand_affiliations'] => { status: 201, body: { id: 5, artwork_url: nil } })
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        Dir.mktmpdir do |dir|
          file = File.join(dir, 'logo.png')
          File.binwrite(file, 'p' * 200)
          status, out, err = run_cli(['brand-affiliations', 'create', '10', '--headline', 'Acme', '--file', file])
          assert_equal 0, status, err
          assert_match(/Created brand affiliation 5/, out)
          assert_match(/did not attach the artwork/, err)
        end
      ensure
        api.shutdown
      end
    end
  end

  def test_brand_affiliation_warns_when_replacement_artwork_was_not_attached
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(
        ['GET', '/api/10/brand_affiliations/5'] => { status: 200, body: { id: 5, artwork_url: 'https://example.com/old.png' } },
        ['PATCH', '/api/10/brand_affiliations/5'] => { status: 200, body: { id: 5, artwork_url: 'https://example.com/old.png' } }
      )
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        Dir.mktmpdir do |dir|
          file = File.join(dir, 'logo.png')
          File.binwrite(file, 'p' * 200)
          status, _, err = run_cli(['brand-affiliations', 'update', '10', '5', '--file', file])
          assert_equal 0, status, err
          assert_match(/did not attach the artwork/, err)
        end
      ensure
        api.shutdown
      end
    end
  end

  def test_multipart_sends_nil_as_empty_and_refuses_arrays
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      api = FakeApi.new(['PATCH', '/api/10/episodes/7'] => { status: 200, body: { id: 7 } })
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        Dir.mktmpdir do |dir|
          cover = File.join(dir, 'cover.jpg')
          File.binwrite(cover, 'jpg')
          status, _, err = run_cli(['episodes', 'update', '10', '7', '--artwork-file', cover, '--body', '{"tags":["a"]}'])
          assert_equal 1, status
          assert_match(/tags must be a string, number, or boolean when uploading a file/, err)
          assert_empty api.requests

          status, _, err = run_cli(['episodes', 'update', '10', '7', '--artwork-file', cover, '--title', 'T',
                                    '--body', '{"custom_url":null}'])
          assert_equal 0, status, err
          body = api.requests.last[:body]
          assert_includes body, "name=\"custom_url\"\r\n\r\n\r\n"
          assert_includes body, "name=\"title\"\r\n\r\nT"
        end
      ensure
        api.shutdown
      end
    end
  end

  def test_contributor_bio_and_episode_summary_flags
    dry_run_config do
      status, _, err = run_cli(%w[contributors create 10 --name X --role host --bio hi --url https://x.test --dry-run])
      assert_equal 0, status, err
      assert_match(/"bio": "hi"/, err)
      assert_match(%r{"url": "https://x.test"}, err)

      status, _, err = run_cli(%w[episodes create 10 --title T --summary S --audio-url https://x.test/a.mp3 --dry-run])
      assert_equal 0, status, err
      assert_match(/"summary": "S"/, err)
      assert_match(%r{"audio_url": "https://x.test/a.mp3"}, err)
    end
  end

  def test_episode_downloads_show_count_and_next_page
    with_config do
      Buzzsprout::Config.save(api_token: 'ok', default_podcast_id: 10)
      payload = {
        episodes: [{ id: 7, downloads: [{ app: 'Spotify', device: 'iPhone' }, { app: 'Overcast', device: 'iPhone' }] }],
        pagination: { page: 1, per_page: 2, has_more: true, next_page: 2 }
      }
      api = FakeApi.new(['GET', '/api/10/7/downloads'] => { status: 200, body: payload })
      ENV['BUZZSPROUT_API_BASE'] = api.base
      begin
        status, out, err = run_cli(%w[episode 7 downloads 2026-09-01 --per-page 2])
        assert_equal 0, status, err
        assert_match(/2 downloads on page 1\./, out)
        assert_match(/More: --page 2/, out)
      ensure
        api.shutdown
      end
    end
  end

  def test_team_help_and_typos_print_help_under_oauth
    with_config do
      Buzzsprout::Config.save(auth_method: 'oauth', oauth: { access_token: 'bzsp_oat_x' }, default_podcast_id: 10)
      %w[help lst].each do |verb|
        status, out, err = run_cli(['team', verb])
        assert_equal 0, status, err
        assert_match(/admin or owner access/, out)
        refute_match(/login --api-token/, err)
      end
    end
  end

  def test_transcripts_show_describes_the_public_transcript
    _, out, = run_cli(%w[transcripts --help])
    assert_match(/public transcript \(custom if there is one, else the automatic one\)/, out)
  end
end
