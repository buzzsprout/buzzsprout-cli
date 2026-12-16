# frozen_string_literal: true

module Buzzsprout
  module Commands
    class BrandAffiliations < Base
      USAGE = 'buzzsprout brand-affiliations [command] [flags]'
      HELP_PAGE = {
        summary: 'Manage brand affiliations for a podcast.',
        usage: 'buzzsprout brand-affiliations <command> [podcast_id] [id]',
        aliases: %w[brand-affiliations brand_affiliations brands],
        commands: [
          ['list', 'List affiliations (default)'],
          ['show', 'Show one affiliation'],
          ['create', 'Create an affiliation (--headline, optional --file IMAGE, 100 bytes to 15 MB)'],
          ['update', 'Update an affiliation (optional --file IMAGE, 100 bytes to 15 MB)'],
          ['delete', 'Delete an affiliation'],
          ['assign', 'Assign an affiliation to an episode'],
          ['unassign', 'Unassign an affiliation from an episode']
        ],
        examples: [
          'buzzsprout brand-affiliations',
          'buzzsprout brand-affiliations create --headline "Sponsor"',
          'buzzsprout brand-affiliations update 10 5 --file ./logo.png'
        ]
      }.freeze
      FILE_FLAG_HINT = 'Use --file PATH for brand affiliation artwork.'
      ARTWORK_BYTES = (100..15_000_000).freeze

      def run
        verb = @args.shift || 'list'
        return group_help unless %w[list show create update delete assign unassign].include?(verb)

        send(verb)
      end

      private

      def list
        podcast_id = podcast_id_from_args!
        data = client.get("/#{podcast_id}/brand_affiliations")
        output(data) do
          @formatter.heading("Brand affiliations for podcast #{podcast_id}")
          Array(data).each { |row| @io.puts "#{row['id']}  #{row['headline']}  #{row['url']}" }
        end
        0
      end

      def show
        podcast_id = podcast_id_from_args!
        id = shift_id!('id')
        data = client.get("/#{podcast_id}/brand_affiliations/#{id}")
        output(data) { @formatter.show_record("Brand affiliation #{id}", data, %w[id headline description url artwork_url]) }
        0
      end

      def create
        podcast_id = podcast_id_from_args!
        body = @options.merge_body
        raise 'headline is required' if body['headline'].to_s.empty?

        data = write_affiliation(:post, "/#{podcast_id}/brand_affiliations", body)
        output(data) { @io.puts "Created brand affiliation #{data && data['id']}" }
        0
      end

      def update
        podcast_id = podcast_id_from_args!
        id = shift_id!('id')
        data = write_affiliation(:patch, "/#{podcast_id}/brand_affiliations/#{id}", @options.merge_body)
        output(data) { @io.puts "Updated brand affiliation #{id}" }
        0
      end

      def write_affiliation(method, path, body)
        # The API reads a string `artwork` as an uploaded file id and fails after saving the record.
        raise FILE_FLAG_HINT if body['artwork'].is_a?(String)
        return client.public_send(method, path, body: body) if @options.file.nil?

        artwork = image_part(@options.file, label: 'Artwork')
        raise 'Artwork must be 100 bytes to 15 MB.' unless ARTWORK_BYTES.cover?(artwork[:data].bytesize)

        previous_url = method == :patch ? current_artwork_url(path) : nil
        data = client.public_send(method, path, multipart: body.merge('artwork' => artwork))
        warn_missing_artwork(data, previous_url)
        data
      end

      def current_artwork_url(path)
        current = client.get(path)
        current['artwork_url'] if current.is_a?(Hash)
      end

      # The API saves the affiliation even when it rejects the image, and reports no error.
      # A rejected replacement keeps the old image, so an unchanged URL means it wasn't attached.
      def warn_missing_artwork(data, previous_url = nil)
        return unless data.is_a?(Hash) && data.key?('artwork_url')
        return unless data['artwork_url'].nil? || data['artwork_url'] == previous_url

        @err.puts 'Warning: the API saved the brand affiliation but did not attach the artwork. ' \
                  'Check that the file is a valid PNG, JPEG, GIF, or WebP image.'
      end

      def delete
        podcast_id = podcast_id_from_args!
        id = shift_id!('id')
        data = client.delete("/#{podcast_id}/brand_affiliations/#{id}")
        output(data) { @io.puts "Deleted brand affiliation #{id}" }
        0
      end

      def assign
        podcast_id = podcast_id_from_args!
        episode_id = shift_id!('episode_id')
        brand_id = @options.fields['brand_affiliation_id'] || shift_id!('brand_affiliation_id')
        data = client.post("/#{podcast_id}/episodes/#{episode_id}/brand_affiliations", body: { brand_affiliation_id: brand_id })
        output(data) { @io.puts "Assigned brand affiliation #{brand_id} to episode #{episode_id}" }
        0
      end

      def unassign
        podcast_id = podcast_id_from_args!
        episode_id = shift_id!('episode_id')
        id = shift_id!('id')
        data = client.delete("/#{podcast_id}/episodes/#{episode_id}/brand_affiliations/#{id}")
        output(data) { @io.puts "Unassigned brand affiliation #{id} from episode #{episode_id}" }
        0
      end
    end
  end
end
