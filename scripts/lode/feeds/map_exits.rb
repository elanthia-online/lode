# The map's exit labels: the commands of the room you are in.

# A redrawn map can come with a second picture that has no command words on
# it (data/regional_maps/<picture>.json names it under 'plain', and gives the
# course of its go/climb/door lines under 'ways'). On such a map LODE writes
# the words itself: only for the room the ring is on, the same size at every
# zoom. Each way out has a colour of its own: its words, the dots along its
# line and the room it leads to. Pointing at another room lists its commands. Menu > Exit labels: this room, all (the picture
# with every word on it) or none. Menu > Compass: the rooms your compass
# moves lead to (north, southeast...) are lit too, all in the one soft yellow.
module LodeMap
  EXIT_MODES = %w[room all none].freeze
  EXIT_COMPASS = /\A(?:n|s|e|w|ne|nw|se|sw|north|south|east|west|northeast|northwest|southeast|southwest)\z/i
  # Travel everyone has from everywhere, no way out of this room.
  EXIT_TRAVEL = /event transport|mapdb_seeking_destination|urchin|chronomage|day_?pass|fwi_?trinket|elemental_confluence/i
  EXIT_NOISE = /\A(?:stand|search|look|unhide|kneel|inquire|order confirm)\b|#\{|\A\s*\z/i # not what takes you there
  EXIT_SIZE = 13 # pixels, before A- / A+
  EXIT_LABELS_MAX = 12
  EXIT_DOTS_MAX = 160
  EXIT_TIPS_MAX = 80 # rooms with a list to point at: the nearest ones
  EXIT_WORDS_MAX = 40 # characters
  EXIT_NEAR = 130 # map pixels: rooms this close are joined by dots even when the map gives no line
  EXIT_FAR = 100_000 # map pixels: no picture is larger
  EXIT_EDGE = 4 # pixels from the room a way leads to out to the frame round it
  EXIT_SIDES = [[1, 0], [-1, 0], [0, -1], [0, 1], [1, -1], [-1, -1], [1, 1], [-1, 1]].freeze

  class << self
    def exit_mode = EXIT_MODES.include?(settings['exit_labels']) ? settings['exit_labels'] : 'room'

    # The wordless picture of a map and its lines, or nil when it has none.
    # @return [Hash, nil] image: its name, ways: {[a, b] => points from a to b},
    #   words: [[x, y, w, h]] where names and creature lists are, hidden: rooms
    #   the map leaves out on purpose (a player's home), numbers: {room => the number printed on it}
    def exit_map(name)
      file = File.join(DATA_DIR, 'regional_maps', "#{File.basename(name.to_s, '.*')}.json")
      at = File.file?(file) ? File.mtime(file) : nil
      return @exit_map[2] if @exit_map && @exit_map[0] == name && @exit_map[1] == at

      found = at && read_exit_map(file, name)
      @exit_map = [name, at, found || nil]
      @exit_map[2]
    rescue StandardError => e
      Lode.debug "map exits #{name}: #{e.message}"
      @exit_map = [name, at, nil]
      nil
    end

    # What is not in the shape it should be is left out: a bad file costs the
    # labels it was for, never the map.
    def read_exit_map(file, name)
      data = JSON.parse(File.read(file, encoding: 'UTF-8'))
      plain = data['plain']
      return nil unless plain && data['image'] == name && File.file?(File.join(MAP_DIR, plain))

      spots = ->(v, n) { v.is_a?(Array) && v.size == n && v.all? { |x| x.is_a?(Numeric) && x.between?(-EXIT_FAR, EXIT_FAR) } }
      ways = Array(data['ways']).select { |a, b, pts| a.is_a?(Integer) && b.is_a?(Integer) && pts.is_a?(Array) && pts.any? && pts.all? { |p| spots.(p, 2) } }
      numbers = data['numbers'].is_a?(Hash) ? data['numbers'].select { |_, n| n.is_a?(Integer) || n.is_a?(String) } : {}
      { image: plain, ways: ways.to_h { |a, b, pts| [[a, b], pts] }, words: Array(data['words']).select { |w| spots.(w, 4) },
        hidden: Array(data['hidden']).grep(Integer), numbers: numbers.transform_keys(&:to_i) }.freeze
    end

    # The picture to show for the chosen map: without the words, unless all
    # of them are wanted. @return [Array(Array, Hash), Array(Array, nil)]
    def map_picture(name, dark)
      plain = exit_mode == 'all' ? nil : exit_map(name)
      img = plain && image(plain[:image], dark)
      img ? [img, plain] : [image(name, dark), nil]
    end

    # What to type for a way of the map database, or nil for a compass move,
    # travel from anywhere, or a script that does not say.
    # @param way [String, StringProc]
    def exit_words(way, here: true)
      return nil if way.nil?

      code = nil
      unless way.is_a?(String)
        code = way._dump.to_s
        return nil if code =~ EXIT_TRAVEL

        sent = code.scan(/(?:multifput|dothistimeout|fput|move|put)[\s(]*((?:(?:"[^"\n]*"|'[^'\n]*')[\s,]*)+)/)
                   .flat_map { |(list)| list.scan(/"([^"]*)"|'([^']*)'/).map { |a, b| a || b } }
        hunt = sent.any? { |s| s =~ /\Asearch/i }
        sent = sent.reject { |s| s =~ EXIT_NOISE }.map(&:strip).uniq
        return here ? 'a script takes you' : nil if sent.empty?
        return nil if sent.size == 1 && sent[0] =~ EXIT_COMPASS && code !~ /\bwhile\b|\buntil\b/ # its line shows it

        way = sent.first(2).join(', then ')
        way = "search, #{way}" if hunt
      end
      way = way.strip
      return nil if way.empty? || (code.nil? && way =~ EXIT_COMPASS)

      way.length > EXIT_WORDS_MAX ? "#{way[0, EXIT_WORDS_MAX - 2].rstrip}.." : way
    rescue StandardError
      nil
    end

    # The commands out of a room. @return [Array<Array(Integer, String)>] where to, what to type
    def exits_of(room, hidden = [])
      room.wayto.filter_map do |to, way|
        there = Room[to.to_i]
        next if there.nil? || hidden.include?(to.to_i)

        words = exit_words(way, here: there.image == room.image)
        [there.id, words] if words
      end
    end

    # Colours are places in Lode::MAP_EXIT_COLORS, nil for a way off the map.
    # @return [Hash] size: of the words in pixels, labels: [[x, y, w, h, words, color]], dots: [[x, y, color]],
    #   rooms: [[x, y, w, h, color, number]] where they lead, tips: [[x1, y1, x2, y2, words]]
    def exit_view(room, plain, scale, ox, oy)
      return nil unless plain && exit_mode == 'room'

      on_map = rooms_on(@map)
      font = (suite['font-scale'] || 1).to_f.clamp(*Lode::FONT_RANGE)
      key = [@map, room&.id, scale, ox, oy, font, plain.object_id, on_map.object_id, settings['exit_compass'] ? true : false]
      return @exit_view[1] if @exit_view && @exit_view[0] == key

      @exit_view = [key, build_exit_view(room, on_map, plain, font, scale, ox, oy).freeze]
      @exit_view[1]
    end

    private

    def build_exit_view(room, on_map, plain, font, scale, ox, oy)
      spot = ->(x, y) { [(x * scale) + ox, (y * scale) + oy] }
      middle = ->(r) { (c = coords(r)) && spot.((c[0] + c[2]) / 2.0, (c[1] + c[3]) / 2.0) }
      here = room && room.image == @map ? middle.(room) : nil
      view = { size: (EXIT_SIZE * font).round(1), labels: [], dots: [], rooms: [], tips: exit_tips(room, on_map, plain[:hidden], here, scale, ox, oy) }
      return view unless here

      view[:compass] = exit_compass(room, plain, scale, ox, oy) if settings['exit_compass']
      ring = MARKER / 2
      ways = exits_of(room, plain[:hidden]).first(EXIT_LABELS_MAX).map do |id, words|
        there = Room[id]
        to = there.image == @map ? middle.(there) : nil
        if to && to != here
          drawn = (plain[:ways][[room.id, id]] || plain[:ways][[id, room.id]]&.reverse)&.map { |p| spot.(*p) }
          pts = drawn || [here, to]
          far = length(pts)
          # No line on the map and not next door: say where it goes instead of dotting across it.
          apart = drawn.nil? && far > EXIT_NEAR * scale
          words = exit_to(words, there) if apart
          { words: words, to: id, square: exit_square(coords(there), scale, ox, oy), pts: pts, dots: apart ? [] : exit_dots(pts, scale), at: far <= ring + 60 ? pts[-1] : along(pts, ring + 24) }
        else
          { words: exit_to(words, there), dots: [], at: here }
        end
      end
      # A colour each, in the order they are listed.
      ways.select { |w| w[:to] }.each_with_index { |w, i| w[:color] = i % Lode::MAP_EXIT_COLORS.size }
      view[:rooms] = ways.filter_map { |w| w[:to] && [*w[:square], w[:color], plain[:numbers][w[:to]]] }
      clear = {
        ring: [here[0] - ring, here[1] - ring, here[0] + ring, here[1] + ring],
        squares: on_map.filter_map { |r| (c = coords(r)) && [*spot.(c[0], c[1]), *spot.(c[2], c[3])] },
        words: plain[:words].map { |x, y, w, h| [*spot.(x, y), *spot.(x + w, y + h)] },
        marks: view[:rooms].map { |x, y, w, h| [x - EXIT_EDGE, y - EXIT_EDGE, x + w + EXIT_EDGE, y + h + EXIT_EDGE] },
        dots: ways.flat_map { |w| w[:dots] }, ends: ways.map { |w| w[:at] }, labels: []
      }
      # The ways that end on the map have one right place; the rest fit round them.
      ways.sort_by { |w| w[:pts] ? 0 : 1 }.each do |way|
        b = exit_box(way, here, font, clear)
        clear[:labels] << [b[0], b[1], b[0] + b[2], b[1] + b[3]]
        view[:labels] << [*b, way[:words], way[:color]]
        view[:dots].concat(exit_lead(way[:at], b).map { |d| [*d, way[:color]] }) if way[:pts]
      end
      view[:dots] = (ways.flat_map { |w| w[:dots].map { |d| [*d, w[:color]] } } + view[:dots]).first(EXIT_DOTS_MAX)
      view
    end

    # The rooms a compass move takes you to from here, on this map. @return [Array] [[x, y, w, h, number]]
    def exit_compass(room, plain, scale, ox, oy)
      room.wayto.filter_map do |to, way|
        next unless way.is_a?(String) && way.strip.match?(EXIT_COMPASS)

        there = Room[to.to_i]
        next if there.nil? || there.image != @map || plain[:hidden].include?(there.id) || (c = coords(there)).nil?

        [*exit_square(c, scale, ox, oy), plain[:numbers][there.id]]
      end
    end

    # The command with the room it leads to.
    def exit_to(words, there)
      title = there.title&.first.to_s.delete('[]').strip
      title.empty? ? words : "#{words} > #{title.length > 30 ? "#{title[0, 28].rstrip}.." : title}"
    end

    # A room's square as it is drawn: the small ones beside a square stay small.
    def exit_square(c, scale, ox, oy)
      x1, y1, x2, y2 = [[c[0], ox], [c[1], oy], [c[2], ox], [c[3], oy]].map { |v, o| ((v * scale) + o).round.clamp(0, 65_000) }
      [x1, y1, [x2 - x1, 4].max, [y2 - y1, 4].max]
    end

    # The clearest place for a way's words: beside its far end (or a little
    # way along a long line), on the side it leads to, never on other words of
    # yours, and off the ring, the squares, the other ways and the map's own
    # words where there is room.
    def exit_box(way, here, font, clear)
      at = way[:at]
      w = ((Lode.text_w(way[:words], EXIT_SIZE, strong: true) / Lode.font_scale * font) + 10).ceil
      h = ((EXIT_SIZE * font) + 7).ceil
      zone = [at[0] - w - 90, at[1] - 110, at[0] + w + 90, at[1] + 110]
      over = ->(b, c) { [[b[2], c[2]].min - [b[0], c[0]].max, 0].max * [[b[3], c[3]].min - [b[1], c[1]].max, 0].max }
      squares, words = clear.values_at(:squares, :words).map { |l| l.select { |c| over.(zone, c).positive? } }
      others = clear[:ends].reject { |e| e == at }
      gap_to = ->(b, p) { Math.hypot([b[0] - p[0], 0, p[0] - b[2]].max, [b[1] - p[1], 0, p[1] - b[3]].max) }
      out = [at[0] - here[0], at[1] - here[1]]
      long = Math.hypot(*out)
      best = [10, 20, 34, 50, 70, 95].product(EXIT_SIDES).map do |gap, (sx, sy)|
        x = [at[0] - (w / 2.0) + (sx * ((w / 2.0) + gap)), 0].max
        y = [at[1] - (h / 2.0) + (sy * ((h / 2.0) + gap)), 0].max
        b = [x, y, x + w, y + h]
        turn = long.positive? ? 1 - (((sx * out[0]) + (sy * out[1])) / long / Math.hypot(sx, sy)) : 0 # 0 straight on, 2 back
        cost = gap + (turn * 12) + (over.(b, clear[:ring]) * 2)
        cost += 10_000 if clear[:labels].any? { |k| over.(b, k).positive? }
        cost += clear[:marks].sum { |s| over.(b, s) }
        cost += squares.sum { |s| over.(b, s) * 0.25 } + words.sum { |s| over.(b, s) * 0.08 }
        cost += clear[:dots].count { |dx, dy| dx.between?(b[0] - 3, b[2]) && dy.between?(b[1] - 3, b[3]) } * 12
        cost += 40 if others.any? { |p| gap_to.(b, p) < gap_to.(b, at) }
        [cost, x, y]
      end.min_by(&:first)
      [best[1].round.clamp(0, 65_000), best[2].round.clamp(0, 65_000), w, h]
    end

    # Dots from a way's end to its words when those stand apart from it.
    def exit_lead(at, box)
      x, y, w, h = box
      to = [at[0].clamp(x, x + w), at[1].clamp(y, y + h)]
      far = Math.hypot(to[0] - at[0], to[1] - at[1])
      return [] if far < 16

      (1..((far - 9) / 6).floor).map { |i| along([at, to], 5 + (i * 6)).map { |v| (v - 1.5).round.clamp(0, 65_000) } }
    end

    def length(pts) = pts.each_cons(2).sum { |(x1, y1), (x2, y2)| Math.hypot(x2 - x1, y2 - y1) }

    # The point so far along a line.
    def along(pts, far)
      pts.each_cons(2) do |(x1, y1), (x2, y2)|
        l = Math.hypot(x2 - x1, y2 - y1)
        return [x1 + ((x2 - x1) * far / l), y1 + ((y2 - y1) * far / l)] if l.positive? && far <= l

        far -= l
      end
      pts[-1]
    end

    # Dots along a way, between its two squares.
    def exit_dots(pts, scale)
      total = length(pts)
      edge = (11 * scale) + 3
      count = ((total - (2 * edge)) / 9).floor
      return [] if count.negative?

      (0..count).map { |i| along(pts, edge + (i * 9)).map { |v| (v - 1.5).round.clamp(0, 65_000) } }
    end

    # The commands of the other rooms near you, to point at. Reading them is
    # slow on a map of thousands of rooms, so only as many as are shown, and
    # each room once.
    def exit_tips(room, on_map, hidden, here, scale, ox, oy)
      @exit_words = nil unless @exit_words && @exit_words[0].equal?(on_map)
      @exit_words ||= [on_map, {}]
      seen = @exit_words[1]
      spots = on_map.filter_map { |r| (c = coords(r)) && !(room && r.id == room.id) && [r, box(c, scale, ox, oy)] }
      spots.sort_by! { |_, (x, y)| Math.hypot(x - here[0], y - here[1]) } if here
      spots.lazy.filter_map do |r, (x, y, w, h)|
        words = seen[r.id] ||= exits_of(r, hidden).map(&:last).uniq.join(', ')[0, 200].freeze
        [x, y, x + w, y + h, words] unless words.empty?
      end.first(EXIT_TIPS_MAX)
    end
  end
end
