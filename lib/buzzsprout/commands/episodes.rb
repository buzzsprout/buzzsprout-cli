# frozen_string_literal: true

module Buzzsprout
  module Commands
    class Episodes < Base
      USAGE = 'buzzsprout episodes [command] [flags]'
      HELP_PAGE = {
        summary: 'List and manage episodes for the current podcast.',
        usage: 'buzzsprout episodes <command> [podcast_id] [episode_id]',
        aliases: %w[episodes episode],
        commands: [
          ['list', 'List episodes (default)'],
          ['show', 'Show one episode'],
          ['create', 'Create an episode (--title)'],
          ['update', 'Update episode fields'],
          ['--artwork-file PATH', 'With create or update: upload square cover art'],
          ['--video-thumbnail-file PATH', 'With create or update: upload a 16:9 poster (video plans)'],
          ['publish', 'Publish an episode'],
          ['unpublish', 'Unpublish (set private)'],
          ['<id> downloads DATE', 'Episode downloads for today, yesterday, or YYYY-MM-DD']
        ],
        examples: [
          'buzzsprout episodes list',
          'buzzsprout episodes show 10 788881',
          'buzzsprout episodes create 10 --title "Pilot" --private',
          'buzzsprout episodes update 10 788881 --artwork-file ./cover.jpg',
          'buzzsprout episode 788881 downloads today'
        ]
      }.freeze
      WRITABLE_FIELDS = %w[
        title description artist tags published_at artwork summary season_number episode_number
        episode_type explicit private audio_url artwork_url custom_url premium
        audio_file artwork_file email_user_after_audio_processed
      ].freeze

      def run
        verb = @args.shift
        case verb
        when nil, 'list'
          list
        when 'show'
          show
        when 'create'
          create
        when 'update'
          update
        when 'publish'
          publish(false)
        when 'unpublish'
          publish(true)
        when /\A\d+\z/
          @args.unshift(verb)
          if @args[1] && @args[1] =~ /\A\d+\z/
            show
          else
            list
          end
        else
          group_help
        end
      end

      private

      def list
        podcast_id = podcast_id_from_args!
        episodes = client.get("/#{podcast_id}/episodes")
        output(episodes) do
          @formatter.heading("Episodes for podcast #{podcast_id}")
          Array(episodes).each do |episode|
            vis = episode['private'] ? 'private' : 'public'
            @io.puts "#{episode['id']}  #{episode['title']}  (#{vis}, downloads: #{episode['total_downloads']})"
          end
        end
        0
      end

      def show
        podcast_id = podcast_id_from_args!
        episode_id = shift_id!('episode_id')
        episode = client.get("/#{podcast_id}/episodes/#{episode_id}")
        output(episode) do
          @formatter.show_record("Episode #{episode['id']}", episode, %w[
            id title audio_url artwork_url description artist tags published_at
            duration guid custom_url episode_number season_number episode_type
            explicit private total_downloads
          ])
        end
        0
      end

      def create
        podcast_id = podcast_id_from_args!
        body = @options.merge_body
        raise 'title is required (use --title or --body)' if body['title'].to_s.empty?

        warn_ignored_fields(body)
        episode = write_episode(:post, "/#{podcast_id}/episodes", body)
        output(episode) { @io.puts "Created episode #{episode && episode['id']}: #{episode && episode['title']}" }
        0
      end

      def update
        podcast_id = podcast_id_from_args!
        episode_id = shift_id!('episode_id')
        body = @options.merge_body
        raise 'Provide fields to update (--title, --body JSON, …)' if body.empty? && !episode_files?

        warn_ignored_fields(body)
        if (body.keys & WRITABLE_FIELDS).empty? && !episode_files?
          raise "Nothing to update. Episode fields are: #{WRITABLE_FIELDS.join(', ')}."
        end

        episode = write_episode(:patch, "/#{podcast_id}/episodes/#{episode_id}", body)
        output(episode) { @io.puts "Updated episode #{episode_id}" }
        0
      end

      # Only create and update send the files; every other verb refuses them.
      def reads_episode_files?
        %w[create update].include?(@args.first)
      end

      def warn_ignored_fields(body)
        ignored = body.keys - WRITABLE_FIELDS
        @err.puts "Warning: the API ignores #{ignored.join(', ')} on episodes." unless ignored.empty?
      end

      def episode_files?
        !@options.artwork_file.nil? || !@options.video_thumbnail_file.nil?
      end

      # The API reads a string `artwork` as an uploaded file id and fails with a 404 page.
      def reject_artwork_string!(body, files: true)
        return unless body['artwork'].is_a?(String)

        raise 'Use --artwork-url URL or --artwork-file PATH for episode artwork.' if files

        raise 'Use --artwork-url URL for episode artwork.'
      end

      # Sends image files as multipart fields alongside the other fields.
      def write_episode(method, path, body)
        reject_artwork_string!(body)
        return client.public_send(method, path, body: body) unless episode_files?

        parts = body.dup
        parts['artwork_file'] = image_part(@options.artwork_file, label: 'Artwork') if @options.artwork_file
        if @options.video_thumbnail_file
          parts['video_thumbnail_file'] = image_part(@options.video_thumbnail_file, label: 'Video thumbnail')
        end
        client.public_send(method, path, multipart: parts)
      end

      def publish(private_flag)
        podcast_id = podcast_id_from_args!
        episode_id = shift_id!('episode_id')
        body = @options.merge_body('private' => private_flag)
        reject_artwork_string!(body, files: false)
        episode = client.patch("/#{podcast_id}/episodes/#{episode_id}", body: body)
        verb = private_flag ? 'Unpublished' : 'Published'
        output(episode) { @io.puts "#{verb} episode #{episode_id}" }
        0
      end
    end
  end
end
