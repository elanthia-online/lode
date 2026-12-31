# What you carry, kept up from the game's own lines.

module Lode
  # Lich's Inventory snapshot is one look at everything you carry, for one
  # use. This starts from one and then follows what the game sends anyway:
  # what each hand holds, your worn items, and a container's contents each
  # time it lists them. It never asks for anything, and writes only to itself.
  class InvLive
    MINE = %w[righthand lefthand worn reserved].freeze
    TOKEN = %r{<clearContainer\s+id=["'](\w+)["']\s*/>|<inv\s+id=["'](\w+)["']>(.*?)</inv>|
               <(left|right)(?:\s+exist=["'](-?\d+)["']\s+noun=["']([^"']*)["'])?\s*>([^<]*)</\4>|
               <pushStream\s+id=["'](inv)["']\s*/>|<(popStream)\b[^>]*>}x.freeze
    LINK = %r{<a\s+exist=["'](-?\d+)["']\s+noun=["']([^"']*)["'][^>]*>([^<]*)</a>}.freeze
    LINES = /<(?:clearContainer|inv|left|right|pushStream|popStream)\b/.freeze
    STOWED = /\A\s*\(stowed in\b/i.freeze # LOOT: the lines under it are what went in there
    SOLD = /\btakes the\b.*\binspects the contents carefully\b/i.freeze # a shop took what it wanted out of it
    WORDS = /You |\(stowed in|inspects the contents/.freeze
    PUT = /\AYou (?:put|place|tuck|slip|stow|slide|drop|stuff|sheathe|add)\b/i.freeze
    KEPT = 5000 # the most lines kept while a snapshot is read
    NEAR = 12 # lines a game line may come after a hand emptied and still say where the item went
    MERGED = /\bto (?:your|the) bundle\b|\binto a (?:\w+ )?bundle\b/i.freeze # it is part of the bundle now, and no item
    TIED = /\AYou attach\b/i.freeze # a pouch on a belt is still worn
    INTO = /\b(?:in|into|inside|inside of|within)\s+(?:\w+\s+){0,3}\z/i.freeze

    # One item: a snapshot's, where it is now, or one only the game's lines have named.
    class Item
      attr_reader :id, :relation, :contents
      attr_accessor :parent_item

      def initialize(id, base, name, noun, long, relation)
        @id = id
        @base = base
        @name = name
        @noun = noun
        @long = long
        @relation = relation
        @contents = []
      end

      def name = @base ? @base.name : @name
      def noun = @base ? @base.noun : @noun
      def long = @base ? @base.long : @long
      def parent_id = @parent_item&.id
      def container? = @contents.any? || (@base ? @base.container? : false)
      # One whose contents show is not shut, whatever it was.
      def closed? = @contents.empty? && @base ? @base.closed? : false
      def locked? = @contents.empty? && @base ? @base.locked? : false
      def total_weight = @base ? @base.total_weight : 0
      def used_lbs = @base&.used_lbs
      def space_left = @base&.space_left
      def capacity_lbs = @base&.capacity_lbs
      def in_selector = @base&.in_selector

      def type
        return @base.type if @base

        GameObj.index_or_create(@id, @noun, @name.sub(/\A(?:an?|some|the)\s+/i, ''))&.type
      end
    end

    # Everything carried at one moment, read as a snapshot is.
    class View
      attr_reader :all, :worn, :room_id, :last_updated

      def initialize(items, room_id, at)
        @items = items.freeze
        @all = items.values.freeze
        @worn = @all.select { |it| it.relation == 'worn' }.freeze
        @room_id = room_id
        @last_updated = at
        freeze
      end

      def [](id) = @items[id.to_s]
    end

    def initialize
      @lock = Mutex.new
      @at = {} # id => [relation, the id of what holds it or nil], in the order listed
      @known = {} # id => [the snapshot's item or nil, name, noun, long]
      @hands = { 'righthand' => nil, 'lefthand' => nil }
      @left = {} # id => the line it left a hand on
      @line = 0
    end

    # Before a snapshot is asked for: what the game sends from here on is kept,
    # because the answer can be older than those lines by the time it is whole.
    def asking = @lock.synchronize { @kept = [] }

    # No answer came, or it has been taken in: nothing more to keep, or to ask for.
    # What was put on while an answer was read is still to be asked about (start drops what it kept).
    def no_answer
      @lock.synchronize do
        @unsure = nil if @kept
        @kept = nil
      end
    end

    # Starts again from a snapshot, then goes over the lines sent while it was read.
    def start(snap)
      @lock.synchronize do
        @from = snap
        @at = {}
        @known = {}
        @hands = { 'righthand' => nil, 'lefthand' => nil }
        snap.all.each do |it|
          rel = it.relation.to_s
          id = it.id.to_s
          next unless MINE.include?(rel) || it.parent_item

          @known[id] = [it, it.name, it.noun, it.long]
          @at[id] = [rel, it.parent_item&.id&.to_s]
          @hands[rel] = id if @hands.key?(rel)
        end
        @unsure = @view = @filling = @worn = @stowing = nil
        @left.clear
        @started = Time.now
        Array(@kept).each { |line| read(line) }
        @kept = nil
        @changed = Time.now
      end
    end

    def from = @from

    # When something was put on, or a container sold from, that the game has not said the contents of; nil if nothing was.
    attr_reader :unsure

    # When the last snapshot was taken in.
    attr_reader :started

    # Seconds since anything last moved.
    def still = @changed ? Time.now - @changed : Float::INFINITY

    # @return [View, nil] what is carried now; the same object until something moves
    def view
      @lock.synchronize { @from && (@view ||= build) }
    end

    # A line from the game (in the hook). @return [Boolean] whether anything moved
    def feed(chunk)
      return false unless (@from || @kept) && (@worn || @stowing || chunk.match?(LINES) || (@left.any? && chunk.include?('exist=')) || chunk.match?(WORDS))

      @lock.synchronize do
        chunk.each_line { |line| @kept << line } if @kept && @kept.size < KEPT
        return false unless @from

        was = @at.dup
        chunk.each_line { |line| read(line) }
        moved = was != @at
        if moved
          @view = nil
          @changed = Time.now
        end
        moved
      end
    end

    private

    def read(line)
      pos = 0
      while (m = TOKEN.match(line, pos))
        worn_text(line[pos...m.begin(0)]) if @worn
        pos = m.end(0)
        if m[1] then empty_box(m[1])
        elsif m[2] then boxed(m[2], m[3])
        elsif m[4] then hold("#{m[4]}hand", m[5], m[6], m[7])
        elsif m[8] then @worn = []
        elsif m[9] then worn_done
        end
      end
      rest = line[pos..]
      return worn_text(rest) if @worn

      @line += 1
      @left.delete_if { |_, n| @line - n > NEAR }
      return if stowed(rest) || (rest.match?(PUT) && put_line(rest))

      sold(rest) if rest.match?(SOLD)

      left_line(rest) if @left.any? && !rest.match?(/<component\b/) && !rest.match?(TIED)
    end

    def know(id, noun, link, text)
      @known[id] ||= begin
        plain = Lode.unentity(text.gsub(/<[^>]+>/, '')).strip
        name = plain[/\A.*?#{Regexp.escape(Lode.unentity(link))}/] || Lode.unentity(link)
        [nil, name, noun, plain]
      end
    end

    def take_out(id)
      @at.delete(id)
      @hands.each { |side, held| @hands[side] = nil if held == id }
    end

    # Whether box is id, or somewhere inside it.
    def inside?(box, id)
      64.times do
        return true if box == id

        box = @at[box]&.last or return false
      end
      true
    end

    # A list is about to come, or the container was shut: only its heading,
    # which an open one with nothing in it has too, says it is a list.
    def empty_box(key)
      @filling = [key, nil]
    end

    def fill_from(id)
      @filling[1] = id
      @at.delete_if { |_, (rel, box)| rel == 'in' && box == id }
    end

    # A container's line: its heading names it, the others are what is in it.
    def boxed(key, text)
      return unless @filling && @filling[0] == key

      m = LINK.match(text) or return
      if text.match?(/\A(?:In|On) (?:the|your|an?) .*:\s*\z/)
        fill_from(m[1]) unless @filling[1] == m[1]
        return
      end
      id = m[1]
      box = @filling[1] or return
      return if inside?(box, id)

      know(id, m[2], m[3], text)
      take_out(id)
      @at[id] = ['in', box]
    end

    def hold(side, id, noun, name)
      old = @hands[side]
      return if old == id

      if old && @at[old]&.first == side
        @at.delete(old)
        @left[old] = @line
      end
      @hands[side] = nil
      return unless id

      know(id, noun, name, name)
      take_out(id)
      @hands[side] = id
      @at[id] = [side, nil]
    end

    def worn_text(text)
      m = LINK.match(text) or return
      know(m[1], m[2], m[3], text)
      @worn << m[1]
    end

    def worn_done
      list = @worn or return
      @worn = nil
      return if list.empty?

      @at.delete_if { |id, (rel, _)| rel == 'worn' && !list.include?(id) }
      list.each do |id|
        next if @at[id]&.first == 'worn'

        # One held or carried until now is known, and so is what is in it.
        @unsure = Time.now unless @at.key?(id) || @known[id][0]
        take_out(id)
        @at[id] = ['worn', nil]
      end
    end

    # "You put a ... in your ...": the game may not list that container again.
    def put_line(line)
      item, box = line.to_enum(:scan, LINK).map { Regexp.last_match }.first(2)
      return unless item && box && item.post_match[0...(box.begin(0) - item.end(0))].match?(INTO)
      put_in(item, item[3], box[1])
    end

    # @return [Boolean, nil] whether it went from somewhere else into a container you carry
    def put_in(item, text, box)
      return if @at[item[1]]&.last == box || !@at.key?(box) || inside?(box, item[1])

      know(item[1], item[2], item[3], text)
      take_out(item[1])
      @left.delete(item[1])
      @at[item[1]] = ['in', box]
      true
    end

    # LOOT: "(stowed in a leather satchel)", then a line for each thing in it.
    # @return [Boolean] whether the line was one of those
    def stowed(line)
      if line.match?(STOWED)
        @stowing = LINK.match(line)&.[](1)
        return true
      end
      item = LINK.match(line) if @stowing && line.match?(/\A\s+\S/)
      unless item
        @stowing = nil
        return false
      end

      put_in(item, line, @stowing)
      true
    end

    # What was sold out of a container you carry is not always listed again.
    def sold(line)
      return unless line.scan(LINK).any? { |(id)| @at.key?(id) }

      @unsure = @changed = Time.now
    end

    # A line naming what just left a hand and, after it, something you carry
    # that holds things: "You hang the mace from one of the straps on your
    # harness". Items have messages of their own, so no verb is looked for.
    def left_line(line)
      links = line.to_enum(:scan, LINK).map { Regexp.last_match(1) }
      i = links.index { |id| @left.key?(id) && !@at.key?(id) } or return
      id = links[i]
      box = links[(i + 1)..].reverse.find { |b| holds?(b) && !inside?(b, id) } or return
      return merged(id, box, line) if line.match?(MERGED)

      @at[id] = ['in', box]
      @left.delete(id)
    end

    # The bundle is listed where it is, in case the game has not listed it yet.
    def merged(id, box, line)
      @left.delete(id)
      made = line.to_enum(:scan, LINK).map { Regexp.last_match }.reject { |m| m[1] == id || m[1] == box || @at.key?(m[1]) }.last or return
      know(made[1], made[2], made[3], made[3])
      @at[made[1]] = ['in', box]
    end

    def holds?(id) = @at.key?(id) && (@known[id][0]&.container? || @at.any? { |_, (_, box)| box == id } || false)

    def build
      items = @at.to_h { |id, (rel, _)| [id, Item.new(id, *@known[id], rel)] }
      @at.each do |id, (_, box)|
        next unless box && items[box]

        items[id].parent_item = items[box]
        items[box].contents << items[id]
      end
      mine = items.select { |_, it| carried?(it) }
      View.new(mine, @from.room_id, @changed)
    end

    def carried?(item)
      64.times do
        return true if MINE.include?(item.relation)

        item = item.parent_item or return false
      end
      false
    end
  end
end
