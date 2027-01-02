# The map in words, for the simple page.

module LodeMap
  WAY_ORDER = %w[north northeast east southeast south southwest west northwest up down out].freeze
  WAYS_MAX = 60

  class << self
    # The room the map is on: yours, or the one you looked up. Its ways out
    # each with the room it leads to.
    # @return [Hash] room: its number, title:, map: its map's name, found: true
    #   when it is not yours, note:, ways: [[room number, what to type, title]], dialog: the box that is open,
    #   mates: your other characters, in words, track: whether they are shown and kept together
    def words
      room = marker_room
      return { dialog: @dialog } unless room

      { room: room.id, title: room_title(room), map: room.image && map_name(room.image), found: @fake_room && @fake_room != Room.current&.id ? true : false, track: Lode.track_mode,
        note: notes[room.id.to_s], ways: ways_of(room), dialog: @dialog, mates: mate_words }
    end

    # Walks you to a room, as a click on it does.
    def walk(id)
      room = Room[id.to_i] or return respond('[map: no matching room found]')
      start_script('go2', [room.id.to_s, '_disable_confirm_'])
    end

    private

    def mate_words = Lode.track_spots.map { |name, id, _| "#{name}: #{room_title(Room[id])}, room #{id}" }

    def room_title(room) = room.title&.first.to_s.delete('[]').strip

    # Reading a room's ways costs a little, so they are kept until the room is another.
    def ways_of(room)
      key = [room.id, room.wayto.size, room.object_id]
      return @ways[1] if @ways && @ways[0] == key

      hidden = room.image ? Array((exit_map(room.image) || {})[:hidden]) : []
      list = room.wayto.filter_map do |to, way|
        there = Room[to.to_i]
        next if there.nil? || hidden.include?(there.id)

        said = way_said(way) or next
        title = room_title(there)
        title = "room #{there.id}" if title.empty?
        [there.id, said, there.image == room.image ? title : "#{title}, on another map"]
      end
      list = list.sort_by.with_index { |(_, said, _), i| [WAY_ORDER.index(said) || WAY_ORDER.size, i] }.first(WAYS_MAX)
      @ways = [key, list.freeze]
      list
    end

    # What a way is typed as; nil for travel that starts anywhere, which is no way out of this room.
    def way_said(way)
      return way.strip[0, EXIT_WORDS_MAX] if way.is_a?(String) && !way.strip.empty?
      return nil if way.nil? || way.is_a?(String) || way._dump.to_s =~ EXIT_TRAVEL

      exit_words(way) || way._dump.to_s[/["']([a-z]+)["']/, 1] || 'a script takes you'
    end
  end
end
