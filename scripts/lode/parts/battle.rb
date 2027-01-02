# The creatures of the room, side by side and facing you.

module Lode
  # --- the Battle part (L6) ------------------------------------------------------
  # Every creature in a place of its own, standing on one floor line: its
  # statuses over its head, the damage it takes on its body, its health as a bar
  # with the numbers in it under it. A click targets it. The dead take no place:
  # the heading counts them by noun, and a click there loots one. The pictures
  # are pictures of its kind (BattleArt); a kind without one has the creature sign.
  BATTLE_START = [480, 180].freeze # its size when first shown with no story to go under
  BATTLE_H = 200 # under the story: its height, but no more than BATTLE_SHARE of the story's
  BATTLE_SHARE = 0.4
  BATTLE_STORY_MIN = 120 # the least that has to stay of the story
  BATTLE_SLOT = 64 # the narrowest a creature's place gets, before the rest are a number
  BATTLE_SLOT_TEXT = 110 # the same, in text only
  BATTLE_GROUP_CELL = [150, 230].freeze # one of your group: the narrowest and the widest
  BATTLE_GROUP_BAR = 4
  BATTLE_GROUP_ALIGNS = { 'left' => 'At the left', 'center' => 'In the middle', 'right' => 'At the right',
                          'doll' => 'Your group under your doll, where there is room' }.freeze
  BATTLE_GROUP_MARKS = 4 # the most statuses before a name
  BATTLE_GROUP_WIDE = 320 # the widest one of them is with a line of injuries, which wants the room
  # An area in few letters, for the line of injuries under one of your group.
  BATTLE_AREAS = { 'head' => 'head', 'neck' => 'neck', 'rightEye' => 'R eye', 'leftEye' => 'L eye', 'chest' => 'chest', 'abdomen' => 'abdomen', 'back' => 'back',
                   'rightArm' => 'R arm', 'leftArm' => 'L arm', 'rightHand' => 'R hand', 'leftHand' => 'L hand', 'rightLeg' => 'R leg', 'leftLeg' => 'L leg',
                   'rightFoot' => 'R foot', 'leftFoot' => 'L foot', 'nsys' => 'nerves' }.freeze
  BATTLE_BARS_SIZE = [75, 300].freeze # percent of their own size
  BATTLE_BARS_STEP = 25 # from the right-click menu
  BATTLE_BARS_LEAST = 0.6 # as small as they get where there is no room
  BATTLE_KEEP = 32 # and the picture height they leave the creatures
  BATTLE_HAZARDS = 0.25 # the most of the width hazards take from the creatures
  BATTLE_HAZARD_GROW = 0.375 # their size, of the tallest creature's
  BATTLE_HAZARD_MOST = 64 # and the largest they get: they are what the room has, the creatures what you fight
  BATTLE_DEAD_FADE = 0.3 # how much of a dead creature's picture is left
  BATTLE_HP_SHOWS = { 'numbers' => 'Health as numbers (412/603)', 'percent' => 'Health as percent (68%)', 'both' => 'Health as both (412/603 68%)' }.freeze
  BATTLE_FACES = { 'right' => 'Creatures face right', 'left' => 'Creatures face left' }.freeze
  # The dead: counted in the heading, left where they stood as a faded picture, both, or neither.
  BATTLE_DEADS = { 'count' => 'Counted in the heading', 'greyed' => 'Greyed out where they stand', 'both' => 'Greyed out, and counted in the heading', 'off' => 'Not shown' }.freeze
  BATTLE_FORMATIONS = { 'dynamic' => 'Dynamic: the creatures are sized to fill the part', 'fixed' => 'Fixed: one size, and each keeps its place' }.freeze
  # Where the creatures of the dynamic formation stand in the room they have, while they do not fill it.
  BATTLE_JUSTIFIES = { 'left' => 'Dynamic: they stand at the left', 'center' => 'Dynamic: they stand in the middle', 'right' => 'Dynamic: they stand at the right' }.freeze
  # The fixed formation's numbers: [setting, least and most, the menu's step, the usual one].
  BATTLE_FIXED = { 'size' => ['battle-fixed-size', [48, 240], 16, 96], 'space' => ['battle-fixed-space', [40, 150], 10, 100], 'rows' => ['battle-fixed-rows', [1, 4], 1, 1] }.freeze
  BATTLE_FIXED_COLS = 4 # creatures that fill their rows are no wider than leaves this many places side by side
  BATTLE_FIXED_FILL = 320 # and no larger than this
  BATTLE_FORM_PIC = [264, 96].freeze # the formation's sketch in its menu
  BATTLE_FORM_YOU = 30 # the room your shape has in it
  BATTLE_FIXED_LEAST = 24 # as small as its creatures get where the rows asked for do not fit
  BATTLE_UP = %w[flying hovering airborne].freeze # these are drawn off the floor
  BATTLE_INK = rgb(255, 226, 120) # the damage
  BATTLE_LAYER_ROOM = 8 # layers of the part kept for its background, its edge and the count of those left off

  # A hit's number: how long it is up, how far it rises (of the picture), its steps.
  BATTLE_HIT_MS = 1800
  BATTLE_YOU = 'you'.freeze # the hits on you, among the creatures'
  BATTLE_YOU_MS = BATTLE_HIT_MS * 2 # a number over your doll is up twice as long as one over a creature
  BATTLE_YOU_MOST = 4 # as many of them at once, the newest
  BATTLE_YOU_INK = rgb(255, 64, 52) # red: it is your own blood
  BATTLE_YOU_GROW = 2 # and twice the size of a creature's
  BATTLE_YOU_LAYERS = 96 # and the layers they may take: fewer steps and shadows where they would take more
  BATTLE_HIT_RISE = 0.3
  BATTLE_HIT_STEPS = 10
  # A creature struck turns red this long, and not again within the second, so nothing flashes fast.
  BATTLE_FLASH_MS = 160
  BATTLE_FLASH_REST = 1000

  # The creatures' pictures: data/lode/creatures/<kind>.png, by the kind's name in Lich.
  module BattleArt
    FOLDER = 'creatures'

    LOOK_SECONDS = 5 # between two looks for a set another LODE downloaded

    LEFT = 'creatures_left' # the same pictures facing the other way: made here, never downloaded
    LEFT_MADE = 'made.txt' # written there when every picture was gone through: what is older than it is not tried again

    @all = nil # looked for again when LODE is loaded again
    @left = {} # the file names that have their mirrored one
    @turned = nil # the set that is mirrored already

    def self.forget
      @all = nil
      @left = {}
      @turned = nil # (and what is owed is counted again: it goes by the set)
    end

    def self.slug(name) = name.to_s.downcase.gsub(/[^a-z0-9]+/, '_').gsub(/\A_|_\z/, '')

    # { slug => [file name, width, height] }
    def self.all
      if @all.nil? || Time.now.to_i - @looked >= LOOK_SECONDS
        @looked = Time.now.to_i
        note = File.join(DATA_DIR, 'lode', FOLDER, CreatureArt::NOTE)
        set = File.file?(note) ? File.mtime(note) : nil
        forget unless set == @set
        @set = set
        # The mirrored ones deleted meanwhile: none is named until it is made again.
        @left, @turned, @owed_for = {}, nil, nil unless @left.empty? || File.directory?(File.join(DATA_DIR, 'lode', LEFT))
      end
      @all ||= Dir.glob(File.join(DATA_DIR, 'lode', FOLDER, '*.png')).each_with_object({}) do |path, found|
        head = File.binread(path, 24).to_s
        next unless head.bytesize == 24 && head.byteslice(1, 3) == 'PNG'

        w, h = head.unpack('x16NN')
        found[slug(File.basename(path, '.png'))] = [File.basename(path), w, h].freeze if w.positive? && h.positive?
      end.freeze
    end

    # A creature's: its kind's, or the longest name its own ends with (a boss has words before its kind's).
    def self.find(*names)
      names.compact.map { |n| slug(n) }.each do |s|
        return s if all.key?(s)

        near = all.keys.select { |k| s.end_with?("_#{k}") }.max_by(&:size) || shortened(s) || alike(s)
        return near if near
      end
      nil
    end

    # These take the place of the first word of a longer name: a masked goliath plunderer comes back as a ghostly goliath plunderer.
    INSTEAD = /\A(?:ghostly|spectral|grizzled|ancient)_(?=[a-z0-9]+_)/.freeze

    # One picture for a kind that has another word in its name for everybody: an urnon shard's fiend is made after
    # whoever calls it (a demonic human fiend, a demonic empath fiend).
    ALIKE = { /\Ademonic_[a-z_]+_fiend\z/ => 'demonic_fiend' }.freeze

    def self.alike(slug) = ALIKE.find { |name, art| slug.match?(name) && all.key?(art) }&.last

    # The one kind whose name ends the same; nil when there is none, or more than one.
    def self.shortened(slug)
      return unless slug.match?(INSTEAD)

      ending = "_#{slug.sub(INSTEAD, '')}"
      kinds = all.keys.select { |k| k.end_with?(ending) }
      kinds.first if kinds.size == 1
    end

    # Its picture for a page; left: the mirrored one, once that is made (WebUI refuses a page that names a missing picture).
    def self.url(src, art, left: false)
      file = all[art][0]
      "#{src[:prefix]}#{left && @left[file] ? LEFT : FOLDER}/#{file}"
    end

    # How many face left by now: a page that wants them is drawn again as they come.
    def self.left_count = @left.size

    # What facing left has still to make: how many pictures, and their bytes. [0, 0] once each
    # has its copy, and while they are being made. Counted once for a set.
    # @return [Array(Integer, Integer)]
    def self.left_owed
      pics = all
      return [0, 0] if pics.empty? || @turned.equal?(pics) || @turning&.alive?
      return @owed if @owed_for.equal?(pics)

      dir = File.join(DATA_DIR, 'lode', LEFT)
      made = File.join(dir, LEFT_MADE)
      made = File.file?(made) ? File.mtime(made) : nil
      there = File.directory?(dir) ? Dir.children(dir).to_h { |file| [file, true] } : {} # (one look at the folder, not one a picture)
      count = bytes = 0
      pics.each_value do |file, _, _|
        from = File.stat(File.join(DATA_DIR, 'lode', FOLDER, file))
        next if there[file] && File.mtime(File.join(dir, file)) >= from.mtime
        next if made && made >= from.mtime # (one that cannot be turned is not asked about again)

        bytes += from.size
        count += 1
      rescue SystemCallError
        next
      end
      @owed_for = pics
      @owed = [count, bytes].freeze
    end

    # Every picture mirrored into data/lode/creatures_left, in a thread of its
    # own: once for a set, and again for a picture that is newer than its copy.
    def self.face_left
      pics = all
      return if @turned.equal?(pics) || @turning&.alive?

      @turning = Thread.new do
        turn(pics)
      rescue StandardError => e
        Lode.debug("creature pictures facing left: #{e.class}")
      ensure
        @turned = pics # whatever went wrong is tried again at the next start, not at every look
      end
    end

    # One that cannot be read, mirrored or written is left as it is drawn.
    def self.turn(pics)
      dir = File.join(DATA_DIR, 'lode', LEFT)
      FileUtils.mkdir_p(dir)
      pics.each_value do |file, _, _|
        from = File.join(DATA_DIR, 'lode', FOLDER, file)
        to = File.join(dir, file)
        unless File.file?(to) && File.mtime(to) >= File.mtime(from)
          @left.delete(file)
          png = flipped(File.binread(from)) or next
          File.binwrite("#{to}.#{Process.pid}.part", png)
          File.rename("#{to}.#{Process.pid}.part", to)
          sleep 0.005 # (the game comes first)
        end
        @left[file] = true
      rescue SystemCallError, Zlib::Error
        next
      end
      File.write(File.join(dir, LEFT_MADE), "#{pics.size}\n") rescue nil
    end

    # A picture's bytes, left and right changed over: each row of it backwards.
    # nil for one that is not what the set is made of (8 bits, a palette, plain rows).
    def self.flipped(png)
      parts = Pictures.chunks(png)
      width, height, depth, type, _, _, lace = parts.assoc('IHDR')[1].unpack('NNC5')
      return nil unless [depth, type, lace] == [8, 3, 0]

      rows = Zlib::Inflate.inflate(parts.select { |name, _| name == 'IDAT' }.map(&:last).join)
      line = width + 1
      return nil unless rows.bytesize == height * line && (0...height).all? { |y| rows.getbyte(y * line).zero? }

      turned = (0...height).map { |y| "\0".b + rows.byteslice((y * line) + 1, width).reverse }.join
      first = parts.index { |name, _| name == 'IDAT' }
      kept = parts.reject { |name, _| name == 'IDAT' }.insert(first, ['IDAT', Zlib::Deflate.deflate(turned)])
      png.byteslice(0, 8) + kept.map { |name, data| Pictures.chunk(name, data) }.join
    end
  end

  # How large a kind is drawn, 1 the largest: a halfling near a gigas looks
  # small, but never so small that it cannot be read.
  def self.battle_grow(feet, max_hp)
    return max_hp.to_i >= 2000 ? 1.0 : 0.8 unless feet.to_f.positive?

    ((feet / 30.0)**0.25).clamp(0.6, 1.0).round(2)
  end

  # The places: [how many are drawn, a place's width, the first one's x].
  def self.battle_places(count, w, tall, least)
    fit = [(w - 8) / least, 1].max
    shown = [count, fit].min
    wide = [(w - 8) / [shown, 1].max, [(tall * 1.5).round, wide_px(BATTLE_SLOT_TEXT)].max].min
    [shown, wide, (w - (wide * shown)) / 2]
  end

  # Those drawn when there are more than places: the first that came, but a
  # phylactery is never the one left out, since it is the one with a deadline, nor is a boss,
  # and the dead that still stand there go before anything living does.
  def self.battle_drawn(list, shown)
    return list.first(shown) unless list.size > shown && list.any? { |cr| cr[:relic] || cr[:dead] || cr[:boss] }

    list.each_with_index.sort_by { |cr, i| [cr[:relic] ? 0 : (cr[:dead] ? 2 : (cr[:boss] ? 0 : 1)), i] }.first(shown).sort_by(&:last).map(&:first)
  end

  # A creature's name in width pixels: it loses its first words, never the last, which says what it is.
  def self.battle_name(name, width)
    words = name.to_s.split
    words.shift while words.size > 1 && text_w(words.join(' '), BODY_SIZE) > width
    clip_w(words.join(' '), width, BODY_SIZE)
  end

  def self.battle_hp(hp, show)
    hp_text(hp, { 'percent' => %w[percent], 'both' => %w[current max percent] }.fetch(show, %w[current max]))
  end

  # m: the page's model, for your own bars, doll and effects.
  def self.battle_layers(l, src, bt, w, h, m = {})
    bt ||= {}
    base = l.size
    whole = h
    section(l, 0, 'BATTLE', w: w)
    fallen, list = (bt[:list] || []).partition { |cr| cr[:dead] }
    list = bt[:list] || [] if battle_dead_stands?(bt)
    in_window('battle') do
      battle_fallen(l, src, fallen, bt, w - battle_get(l, src, bt[:art], w))
      side = battle_side_plan(bt, m, w, h, src)
      # Your bars: under the doll when that is asked and there is room, else along the bottom.
      if bt[:bars] && !(side && (side[:bars] || side[:grid]))
        h -= battle_bars(l, src, m, bt, w, h)
        side = battle_side_plan(bt.merge(doll: bt[:doll]&.merge(bars: false)), m, w, h, src)
      end
      @battle_doll_drawn = side && (side[:zoom] * 100).round unless bt[:whole] # (for its menu: the size it has room for)
      x0, wide, foot, mine = battle_side(l, src, m, side, w, h)
      bt = battle_group_under(l, src, bt, side && [mine, side[:w]], foot, h) || bt
      # The map behind the creatures: under all of the part, its strip over the top of their side.
      back = battle_map(src, bt, m[:battle_map], [x0, title_px, wide, h - title_px], [w, whole])
      # Who is apart from your group: over the map here, or where no map shows at all (MAP can be behind another tab).
      elsewhere = m[:map] && (m[:map][:detached] || part_shown?(m[:l6], 'map'))
      over = title_px + (back ? back[:high] : 0)
      apart, = map_apart(back || !elsewhere ? m[:track] : nil, wide, h - over)
      apart = apart ? shift(apart, x0, over) : []
      field = []
      found = battle_loot(bt[:loot], x0, wide, title_px + (back ? back[:high] : 0), h, bt[:whole] ? {} : @battle_spots)
      Thread.current[:lode_plate] = back && back[:plate]
      battle_field(field, src, bt.merge(face: side ? (side[:left] ? 'left' : 'right') : bt[:face]), list,
                   { w: wide, h: h, used: l.size + battle_map_size(back) + found.size + apart.size, strip: back ? back[:high] : 0, none: fallen.empty? || !battle_dead_counted?(bt) })
      field = shift(field, x0, 0)
      next l.concat(field, found, apart) unless back

      l.concat(battle_map_aimed(field, back, [x0, wide], @battle_field[:top], h), back[:strip], found, apart)
      # (In a box of its own the picture only says so: battle_map_live takes it out.)
      boxed = battle_map_live?(bt[:map]) && l.any? { |ly| ly[:key] == BATTLE_MAP_AREA }
      l.insert(base, *(boxed ? back[:under].first(1) : back[:under]))
    ensure
      Thread.current[:lode_plate] = nil
    end
  end

  BATTLE_LOOT_W = 240 # the most the list of what a search gave takes, across
  # A find is white where it lies and yellow once you hold it; a boost, which is given and not picked up, green.
  BATTLE_LOOT_INK = { found: rgb(255, 255, 255), got: rgb(255, 220, 90), 'boost' => rgb(120, 214, 150) }.freeze

  # What your searches and skinning gave (feeds/loot.rb): each find over the
  # creature it came from, where that one was last drawn (spots), the newest
  # on top; the finds of a creature that was never drawn, at the top right of
  # the creatures' side. On dark plates, each for its time. Nothing to click.
  # @return [Array<Hash>] its layers (none with nothing found, or no room)
  def self.battle_loot(loot, x0, wide, top, h, spots = nil)
    list = Array(loot)
    most = [wide - 8, BATTLE_LOOT_W].min
    rows = [(h - top - 4) / row_px, 0].max
    return [] if list.empty? || most < 60 || rows.zero?

    l = []
    over, loose = list.partition { |one| one[:id] && (spots || {})[one[:id].to_s] }
    over.group_by { |one| one[:id].to_s }.each do |id, finds|
      x, w, y = spots[id]
      mid = x0 + x + (w / 2)
      finds.first(rows).each_with_index do |one, i|
        text = clip_w(one[:text].to_s, most - 8, BODY_SIZE)
        tw = text_w(text, BODY_SIZE).ceil + 8
        at = (mid - (tw / 2)).clamp(x0 + 4, [x0 + wide - tw - 4, x0 + 4].max)
        battle_find(l, one, text, at, [[y, top + 2].max, h - (row_px * finds.first(rows).size) - 2].min + (row_px * i), tw)
      end
    end
    loose.first(rows).each_with_index do |one, i|
      text = clip_w(one[:text].to_s, most - 8, BODY_SIZE)
      tw = text_w(text, BODY_SIZE).ceil + 8
      battle_find(l, one, text, x0 + wide - tw - 4, top + 2 + (row_px * i), tw)
    end
    xs = l.select { |one| one[:kind] == :rectangle }
    l << { kind: :region, key: 'tip_battle_loot', x1: xs.map { |one| one[:x] }.min, y1: xs.map { |one| one[:y] }.min, x2: xs.map { |one| one[:x] + one[:w] }.max,
           y2: xs.map { |one| one[:y] + one[:h] }.max, label: clip("Found: #{list.map { |one| one[:text] }.join(', ')}", 200) }
  end

  # One find: its words on a plate of their own width. One in your hands is said brighter.
  def self.battle_find(l, one, text, x, y, w)
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: row_px, color: rgb(8, 10, 14, 0.78) }
    label(l, x + 4, y, w - 8, row_px, text, BATTLE_LOOT_INK[one[:kind]] || BATTLE_LOOT_INK[one[:got] ? :got : :found], align: :center, size: BODY_SIZE, strong: one[:got] == true)
  end

  # The players along the top, the creatures and the hazards, in at[:w] by at[:h]
  # from the left edge. used: the layers the part has already; none: say so when there are no creatures.
  def self.battle_field(l, src, bt, list, at)
    w, h = at.values_at(:w, :h)
    top = title_px + at[:strip].to_i # (the strip of the map behind them)
    top += battle_group_row(l, src, bt, w, h, top)
    # (for the formation's sketch in the menu: the field as it is now)
    @battle_field = { w: w, h: h, top: top, px: list_px(:battle), under: battle_under_h(bt), left: bt[:face] == 'left', hazards: bt[:hazards] ? [] : nil } unless bt[:whole]
    hazards = bt[:hazards].to_a.map { |name| name.to_s.downcase }.tally.to_a
    return battle_hazard_test(l, src, w, h, top) if bt[:hazards] && bt[:hazard_test]

    battle_plate(l, 4, top, w - 8, row_px, 'No creatures', align: :start) if list.empty? && at[:none]
    label(l, 4, top, w - 8, row_px, 'No creatures', CAPTION, size: BODY_SIZE) if list.empty? && at[:none]
    return if list.empty? && hazards.empty?

    at = at.merge(top: top, px: list_px(:battle), under: battle_under_h(bt))
    @battle_fixed_drawn = nil unless bt[:whole]
    bosses, rest = bt[:whole] || text_mode? ? [[], list] : list.partition { |cr| cr[:boss] == :mega }
    return battle_crowd(l, src, bt, list, hazards, at) if bosses.empty?

    # A mega boss is as large as there is room for, in the fixed formation too. The
    # others and the hazards keep their end, the one you are at, and what is
    # left of the width: all of it that the boss's picture has no use for, and
    # never less than BATTLE_BOSS_LEAVES of it.
    return battle_crowd(l, src, bt.except(:fixed), bosses, hazards, at) if rest.empty?

    wide = [battle_boss_wide(bosses, at), (w * (1 - BATTLE_BOSS_LEAVES)).floor].min
    left = bt[:face] == 'left'
    { bosses => [wide, left ? w - wide : 0], rest => [w - wide, left ? 0 : wide] }.each do |some, (room, x)|
      part = []
      boss = some.equal?(bosses)
      # The damage on a boss takes no layers the others are drawn with; the boss has its own, however many they are.
      free = LAYER_LIMIT - BATTLE_LAYER_ROOM - at[:used] - l.size - (bosses.size * BATTLE_BOSS_OWN)
      held = boss ? ((rest.size + hazards.size) * BATTLE_BOSS_HOLDS).clamp(0, [free, 0].max) : 0
      was = (@battle_spots || {}).dup
      battle_crowd(part, src, boss ? bt.except(:fixed, :justify) : bt, some, boss ? [] : hazards, at.merge(w: room, of: w, used: at[:used] + l.size + held))
      l.concat(shift(part, x, 0))
      # Where those just drawn are remembered to be: in all of the field, not in their side of it.
      some.map { |cr| cr[:id].to_s }.each do |id|
        spot = (@battle_spots || {})[id]
        @battle_spots[id] = [spot[0] + x, *spot.drop(1)].freeze if spot && !spot.equal?(was[id])
      end
    end
  end

  BATTLE_BOSS_LEAVES = 0.3 # of the width, for the others and the hazards
  BATTLE_BOSS_HOLDS = 12 # layers kept for each of them
  BATTLE_BOSS_OWN = 60 # and for a boss

  # How wide bosses are at the height there is, side by side.
  def self.battle_boss_wide(bosses, at)
    tall = [at[:h] - at[:under] - at[:top] - at[:px] - 3, 16].max
    bosses.sum do |cr|
      _, iw, ih = BattleArt.all[cr[:art]] || [nil, 1, 1]
      [(tall * iw / ih.to_f).ceil + 4, wide_px(BATTLE_SLOT_TEXT)].max
    end + 8
  end

  # The creatures and the hazards in at[:w], from at[:top] down, in the formation that is set.
  def self.battle_crowd(l, src, bt, list, hazards, at)
    return battle_fixed(l, src, bt, list, hazards, at) if bt[:fixed] && !bt[:whole]

    w, h, top, px, under = at.values_at(:w, :h, :top, :px, :under)
    words = text_mode?
    floor = [h - under, top + 16].max # a part too low for it all shows the top of it
    tall = [floor - top - px - 3, 16].max # the tallest a picture gets: a row of statuses stays free over it
    # The hazards stand before the creatures, at the end you are at; the creatures stay in the middle as long as they keep clear of them.
    left = bt[:face] == 'left'
    near = []
    taken = battle_hazards(near, src, hazards, bt, { w: w, top: top, floor: floor, tall: tall, h: h, left: left }, alone: list.empty?)
    l.concat(left ? near : shift(near, [w, 16].max - taken, 0))
    return if list.empty?

    from, room = left ? [taken, [w, 16].max] : [0, [w, 16].max - taken]
    least = words ? BATTLE_SLOT_TEXT : BATTLE_SLOT
    spare = bt[:whole] ? Float::INFINITY : LAYER_LIMIT - BATTLE_LAYER_ROOM - at[:used] - l.size
    # A boss is twice as wide as the others, and they are half as high while one is there: four of their places.
    half = !bt[:whole] && !words && list.any? { |cr| cr[:boss] == :boss } ? 2 : 1
    count = ->(some) { some.sum { |cr| half == 2 && cr[:boss] == :boss ? 2 : 1 } }
    fit, = battle_places(count.(list), room - from, tall / half, least)
    shown = list.size
    shown -= 1 while shown > 1 && count.(battle_drawn(list, shown)) > fit
    line = []
    loop do
      some = battle_drawn(list, shown)
      _, wide, = battle_places(count.(some), room - from, tall / half, least)
      wide = [wide, [(room - from - 8) / [count.(some), 1].max, 1].max].min # (one boss where there is a single place: it gets no more than that)
      last = [room - (wide * count.(some)), from].max # (clear of the hazards, which stand at your end)
      x0 = { 'left' => from, 'right' => last }.fetch(bt[:justify]) { ((w - (wide * count.(some))) / 2).clamp(from, last) }
      line = some.each_with_index.map do |cr, i|
        own = count.([cr])
        battle_creature(src, cr, bt, { x: x0 + (wide * count.(some.first(i))), w: wide * own, top: top, floor: floor, tall: own == half ? tall : tall / half, h: h, px: px, left: left })
      end
      break if shown.zero? || line.sum { |one| one[:layers].size } <= spare

      sum = 0
      shown = [line.take_while { |one| (sum += one[:layers].size) <= spare }.size, shown - 1].min
    end
    battle_effects(l, line, bt[:hits] || {}, top, spare - line.sum { |one| one[:layers].size })
    more = list.size - shown
    mw = [wide_px(60), room - from].min
    battle_plate(l, [room - 4 - mw, from].max, top, mw, row_px, "+#{more} more", align: :end) if more.positive?
    label(l, [room - 4 - mw, from].max, top, mw, row_px, "+#{more} more", CAPTION, align: :end, size: BODY_SIZE) if more.positive?
  end

  # --- the fixed formation -------------------------------------------------------
  # Every creature one size, whatever their number, each in the place it took
  # (its slot, from battle_slots) until it is gone: the first place is the one
  # nearest you, on the side they face, and the rest go out from there in
  # columns of as many rows as are asked. Places closer together than the
  # creatures are wide overlap, the nearer one in front. Nothing moves or
  # changes size as creatures come and go; only the part's own size counts.
  def self.battle_fixed(l, src, bt, list, hazards, at)
    w, h, top, px, under = at.values_at(:w, :h, :top, :px, :under)
    # A boss stands on four places, two by two (battle_cells). Beside a mega boss they are as large as without it, if the room that is left holds one.
    want = bt.merge(fixed: bt[:fixed].merge(rows: battle_rows(bt[:fixed][:rows], list)))
    rows, size, step, over = battle_fixed_shape(want, at.merge(w: at[:of] || w)).values_at(:rows, :size, :step, :over)
    size = [size, [w - 8, 16].max].min if at[:of]
    @battle_fixed_drawn = size
    floor = [h - under, top + 16].max
    left = bt[:face] == 'left'
    # The hazards stand before the creatures, at your end: a stack beside the first place.
    near = []
    taken = battle_hazards(near, src, hazards, bt, { w: w, top: top, floor: floor, tall: size, h: h, left: left }, alone: list.empty?)
    l.concat(left ? near : shift(near, [w, 16].max - taken, 0))
    return if list.empty?

    from, room = left ? [taken, [w, 16].max] : [0, [w, 16].max - taken]
    ends = [size, step].max # the first one's picture starts at the edge, however close they stand
    cols = [((room - from - 8 - ends) / step) + 1, 1].max
    # Beside a mega boss they are smaller before any of them is left out, or stands over the edge; and a part too narrow for its bosses makes room for them.
    need = list.sum { |cr| battle_cells(cr, 0, rows).size }
    bosses = list.count { |cr| battle_cells(cr, 0, rows).size > 1 }
    wanted = (bosses / [rows / 2, 1].max.to_f).ceil * 2 # columns
    while ((at[:of] && (cols * rows < need || ends > room - from - 8)) || cols < wanted) && size > BATTLE_FIXED_LEAST && !text_mode?
      size -= 4
      step = [(size * bt[:fixed][:space] / 100.0).round, 12].max
      ends = [size, step].max
      cols = [((room - from - 8 - ends) / step) + 1, 1].max
    end
    @battle_fixed_drawn = size
    spots, left_off = battle_fixed_spots(list, cols * rows, rows)
    spare = LAYER_LIMIT - BATTLE_LAYER_ROOM - at[:used] - l.size
    line = []
    # (a boss first: none of the others takes the layers it is drawn with)
    spots.each_with_index.sort_by { |cr, slot| [cr && battle_cells(cr, slot, rows)&.size.to_i > 1 ? 0 : 1, slot] }.each do |cr, slot|
      next unless cr && spots.index { |one| one.equal?(cr) } == slot

      two = battle_cells(cr, slot, rows).size > 1 ? 2 : 1
      col, row = slot.divmod(rows)
      mid = left ? from + 4 + (ends / 2) + (step * col) : room - 4 - (ends / 2) - (step * col)
      x = mid - (step / 2) - (two == 2 && !left ? step : 0)
      low = floor - ((over + size + under) * row)
      tall = two == 1 ? size : [(size * 2) + over + under, [low - top - over, size].max].min
      one = battle_creature(src, cr, bt, { x: [x, 0].max, w: step * two, wide: two == 1 ? size : size + step, top: [low - tall - over, top].max, floor: low, tall: tall, h: low + under, px: px, left: left })
      spare -= one[:layers].size
      next left_off += 1 if spare.negative? # the page holds no more: the nearest are the ones drawn

      line << [slot, one]
    end
    line = line.sort_by(&:first).map(&:last)
    battle_effects(l, line.reverse, bt[:hits] || {}, top, [spare, 0].max) # the farthest first, so the nearer stand in front
    return unless left_off.positive?

    # (named where there is room, so it is not read as more of the players over it)
    says = "+#{left_off} more #{left_off == 1 ? 'creature' : 'creatures'}"
    says = "+#{left_off} more" if text_w(says, BODY_SIZE) > room - from - 8
    mw = [text_w(says, BODY_SIZE).ceil + 2, room - from].min
    battle_plate(l, left ? [room - 4 - mw, 0].max : from + 4, top, mw, row_px, says, align: left ? :end : :start)
    label(l, left ? [room - 4 - mw, 0].max : from + 4, top, mw, row_px, says, CAPTION, align: left ? :end : :start, size: BODY_SIZE)
  end

  # The fixed formation's measures in a field (at: its w, h, top, px and under):
  # its rows, a creature's size, from one place to the next, and the room over a
  # head. Filling the rows (fit), a creature is as tall as a row has room for,
  # and no wider than leaves BATTLE_FIXED_COLS places side by side. Else it is
  # the size asked, less where the rows do not fit the height; and too low for
  # the rows at half that size, the part has fewer rows: the size counts for
  # more. As text, a creature is two lines of statuses.
  def self.battle_fixed_shape(bt, at)
    want = bt[:fixed]
    over = text_mode? ? 0 : at[:px] + 3 # a row of statuses over each head
    tall = ->(rows) { ((at[:h] - at[:top]) / rows) - over - at[:under] }
    fill = want[:fit] == true && !text_mode?
    rows = want[:rows]
    rows -= 1 while rows > 1 && tall.(rows) < (fill ? BATTLE_FIXED_LEAST : [want[:size] / 2, BATTLE_FIXED_LEAST].max)
    size = if fill then [tall.(rows), battle_fixed_widest(bt, at[:w], want[:space])].min.clamp(16, BATTLE_FIXED_FILL)
           else [text_mode? ? row_px * 2 : want[:size], tall.(rows)].min.clamp(16, BATTLE_FIXED['size'][1][1])
           end
    { rows: rows, size: size, step: [(size * want[:space] / 100.0).round, text_mode? ? wide_px(BATTLE_SLOT_TEXT) : 12].max, over: over }
  end

  # The widest a creature that fills its row gets in w. The hazards keep all the
  # room they may take when BATTLE shows them, there or not: a room with hazards
  # has as many places, and the creatures the same size.
  def self.battle_fixed_widest(bt, w, space)
    room = (bt[:hazards] ? (w * (1 - BATTLE_HAZARDS)) - 4 : w) - 8
    (room / (([space, 100].max + ((BATTLE_FIXED_COLS - 1) * space)) / 100.0)).floor
  end

  # Whether this Lich's WebUI cuts a picture to another's shape.
  def self.image_mask?
    return @image_mask unless @image_mask.nil?

    variants = (Lich::WebUI::Contract::COMPOSITE_LAYER[:variants] rescue nil) || []
    @image_mask = variants.any? { |v| Array(v.dig(:fields, :kind, :shape, :values)).include?('image') && v[:fields].key?(:mask) }
  end

  # A shape in one color: a picture's outline (a plain box without the pictures).
  def self.battle_shade(src, kind, name, box, color)
    at = { x: box[0].round, y: box[1].round, w: [box[2].round, 2].max, h: [box[3].round, 2].max }
    return { kind: :rectangle, mode: :fill, color: color, **at } unless src[:pics] && Pictures.have?(kind, name)

    shape = Pictures.url(src, kind, name)
    src[:solid] && image_mask? ? { kind: :image, src: src[:solid], mask: shape, tint: color, **at } : { kind: :image, src: shape, tint: color, **at }
  end

  # A sketch of the formation for its menu, to scale: the part's room for the
  # creatures as a frame, you at the side they face, and a box for every place
  # it has as it is now (in a room without hazards), the nearer in front as they
  # are drawn. Dynamic: three that fill the part.
  def self.battle_form_preview(src)
    pw, ph = BATTLE_FORM_PIC
    you = BATTLE_FORM_YOU
    at = @battle_field || { w: 600, h: 200, top: 14, px: 14, under: 33, left: false }
    fw = [at[:w], 40].max
    fh = [at[:h] - at[:top], 40].max
    boxes = in_window('battle') { battle_form_boxes(at, fw, fh) }
    k = [(pw - you - 6) / fw.to_f, (ph - 2) / fh.to_f].min
    dw = fw * k
    dh = fh * k
    x0 = ((pw - you - 4 - dw) / 2) + (at[:left] ? you + 4 : 0) # the two of them in the middle
    y0 = (ph - dh) / 2
    l = [{ kind: :rectangle, mode: :stroke, x: x0.round, y: y0.round, w: dw.round, h: dh.round, color: EDGE_DIM, line_width: 1 }]
    tall = [ph - 2, you * 2].min
    l << battle_shade(src, 'looks/bodies', 'human_m', [(at[:left] ? x0 - 4 - you : x0 + dw + 4) + ((you - (tall / 2)) / 2), [y0 + dh, ph - 1].min - tall, tall / 2, tall], GOLD)
    boxes.each_with_index.reverse_each do |(x, y, bw, bh), i|
      box = [x0 + (x * k), y0 + (y * k), [bw * k, 3].max, [bh * k, 3].max]
      l << { kind: :rectangle, mode: :fill, x: box[0].round, y: box[1].round, w: box[2].round, h: box[3].round, color: i.even? ? rgb(58, 66, 88) : rgb(42, 48, 66) }
      inset = [box[2] * 0.14, 1].max
      l << battle_shade(src, 'status', 'creature', [box[0] + inset, box[1] + inset, box[2] - (2 * inset), box[3] - (2 * inset)], i.even? ? rgb(214, 220, 232) : rgb(150, 158, 178)) if box[2] >= 9
    end
    l
  end

  # The places of the formation chosen, in a field fw by fh: [x, y, w, h] each, the nearest first.
  def self.battle_form_boxes(at, fw, fh)
    low = fh - at[:under]
    unless settings['battle-formation'] == 'fixed'
      # Three of them, as close as a few stand, at the side chosen.
      size = [low - at[:px] - 3, (fw / 3) - 8].min.clamp(8, fw)
      step = [size * 1.5, fw / 3.0].min
      from = { 'left' => 0, 'right' => fw - (step * 3) }.fetch(settings['battle-justify']) { (fw - (step * 3)) / 2 }
      return (0..2).map { |i| [from + (step * i) + ((step - size) / 2), low - size, size, size] }
    end
    want = BATTLE_FIXED.to_h { |what, _| [what.to_sym, battle_fixed_get(what)] }.merge(fit: settings['battle-fixed-fit'] != false)
    rows, size, step, over = battle_fixed_shape({ fixed: want, hazards: at[:hazards] }, at).values_at(:rows, :size, :step, :over)
    ends = [size, step].max
    cols = [((fw - 8 - ends) / step) + 1, 1].max
    (0...[cols * rows, 64].min).map do |i|
      col, row = i.divmod(rows)
      mid = at[:left] ? 4 + (ends / 2) + (step * col) : fw - 4 - (ends / 2) - (step * col)
      [mid - (size / 2), low - ((over + size + at[:under]) * row) - size, size, size]
    end
  end

  # Who stands where in capacity places: each in its slot, and those whose slot
  # is past the last place, or taken, in the free ones. A phylactery is never
  # the one left out: it takes the farthest place from one that is not. Nor is
  # a boss, which is in each of the places it stands on: the others make room.
  # @return [Array(Array, Integer)] the creature of each place (nil: free), and how many have none
  def self.battle_fixed_spots(list, capacity, rows = 1)
    spots = Array.new(capacity)
    put = lambda do |cr, slot|
      cells = battle_cells(cr, slot, rows)
      next false unless cells && cells.last < capacity && cells.all? { |cell| spots[cell].nil? }

      cells.each { |cell| spots[cell] = cr }
      true
    end
    bosses, rest = list.each_with_index.partition { |cr, _| battle_cells(cr, 0, rows).size > 1 }
    kept = bosses.all? { |cr, i| put.(cr, cr[:slot] || i) || (capacity - 1).downto(0).any? { |slot| put.(cr, slot) } }
    unless kept # their places leave none for the last one: side by side from the nearest on, they may all fit
      spots.fill(nil)
      bosses.sort_by { |cr, i| cr[:slot] || i }.each { |cr, _| (0...capacity).any? { |slot| put.(cr, slot) } }
    end
    late = rest.filter_map { |cr, i| cr unless put.(cr, cr[:slot] || i) }
    late.sort_by! { |cr| cr[:relic] ? 0 : 1 }
    spots.each_index { |i| spots[i] ||= late.shift if late.any? }
    late.select { |cr| cr[:relic] }.each do |relic|
      far = spots.rindex { |cr| !cr[:relic] && battle_cells(cr, 0, rows).size == 1 } or break
      spots[far] = relic
    end
    [spots, list.size - spots.compact.uniq(&:object_id).size]
  end

  # What a look says of the dead (a look that says nothing counts them, as the first BATTLE did).
  def self.battle_dead_counted?(bt) = ![false, 'off', 'greyed'].include?(bt[:dead])
  def self.battle_dead_stands?(bt) = %w[greyed both].include?(bt[:dead])

  # A creature's noun: what the heading counts the dead by.
  def self.battle_noun(cr) = (cr[:noun].to_s.empty? ? cr[:name].to_s.split.last : cr[:noun]).to_s.downcase

  # In the heading, up to right: the dead by noun, each with how many there are.
  # A click loots one of that noun. Those there is no room for are a number.
  def self.battle_fallen(l, src, fallen, bt, right)
    return if fallen.empty? || !battle_dead_counted?(bt)

    x = no_titles? ? 4 : text_w('BATTLE', CAP_SIZE, strong: true).ceil + 14
    high = title_px - 2
    sign = text_mode? || !src[:pics] ? text_w('DEAD', CAP_SIZE, strong: true).ceil + 6 : high + 4
    kinds = fallen.group_by { |cr| battle_noun(cr) }.map { |noun, all| [noun, all, text_w("#{noun} x#{all.size}", CAP_SIZE).ceil + 2] }
    more = ->(count) { count.zero? ? 0 : text_w("+#{count}", CAP_SIZE).ceil + 2 }
    fit = kinds.size
    fit -= 1 while fit.positive? && x + sign + kinds.first(fit).sum { |_, _, tw| tw + 8 } + more.(kinds.size - fit) > right - 4
    return if fit.zero? && x + sign + more.(kinds.size) > right - 4 # no room to say anything

    if sign == high + 4 then icon(l, src, 'skull.dead', x, 0, high)
    else label(l, x, 0, sign - 4, high, 'DEAD', CAPTION, size: CAP_SIZE, strong: true)
    end
    x += sign
    kinds.first(fit).each do |noun, all, tw|
      first = all.first
      label(l, x, 0, tw, high, "#{noun} x#{all.size}", VALUE, size: CAP_SIZE)
      l << { kind: :region, key: bt[:test] ? "battle_#{first[:id]}" : "loot_#{first[:id]}", x1: x, y1: 0, x2: x + tw, y2: high,
             label: clip("#{noun} x#{all.size} dead: loot #{first[:full] || first[:name]}", 200), activates: !bt[:test] }
      x += tw + 8
    end
    rest = kinds.drop(fit)
    return if rest.empty?

    label(l, x, 0, more.(rest.size), high, "+#{rest.size}", CAPTION, size: CAP_SIZE)
    l << { kind: :region, key: 'battle_dead_more', x1: x, y1: 0, x2: x + more.(rest.size), y2: high,
           label: clip("+#{rest.size} more dead: #{rest.map { |noun, all, _| "#{noun} x#{all.size}" }.join(', ')}", 200) }
  end

  # In the heading while there are no pictures: the button that downloads them, and how far it is.
  # @return [Integer] how much of the heading's right end it takes
  def self.battle_get(l, src, art, w)
    return 0 unless art && (art[:none] || art[:busy]) && !text_mode?

    text = art[:busy] ? "PICTURES #{art[:busy]}" : 'GET PICTURES'
    cw = chip_width(text)
    return 0 if w - cw - 4 < text_w('BATTLE', CAP_SIZE, strong: true) + 12

    chip(l, src, w - cw - 4, 0, cw, text, art[:busy] ? true : false, key: art[:busy] ? nil : 'battle_art',
                                                                     tip: art[:busy] ? 'Downloading the creature pictures' : art[:said] || "Download the creature pictures from LODE's page on GitHub", state: '')
    cw + 8
  end

  # Your own bars along the bottom, under everything else: the BARS part's, at
  # the size chosen for them alone, on as many rows as the width asks for, and
  # smaller where the creatures over them would have too little room.
  # @return [Integer] the height they take
  def self.battle_bars(l, src, m, bt, w, h)
    rows, k = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]), src)
    return 0 if rows.empty?

    cw, ch = L6_BAR_CELL
    most = h - title_px - battle_under_h(bt) - battle_group_tall(bt) - (list_px(:battle) + 3) - 2
    # The creatures' room can shrink further, but only for the smallest bars there are.
    zoom = (bt[:bars] / 100.0).step(BATTLE_BARS_LEAST, -0.05).find { |z| battle_bars_h(rows.size, z, w) <= most - BATTLE_KEEP }
    zoom ||= BATTLE_BARS_LEAST if battle_bars_h(rows.size, BATTLE_BARS_LEAST, w) <= most - 16
    return 0 unless zoom

    lines = (battle_bars_h(rows.size, zoom, w) / (ch * zoom)).round
    per = (rows.size.to_f / lines).ceil
    x0 = (w - (per * cw * zoom)) / 2
    y0 = h - (lines * ch * zoom)
    with_font(k) do
      rows.each_with_index do |(_, grad, name, frac, value, tip), i|
        one = []
        if bar_art?(src) then bar_art(one, src, 2, 0, frac, *bar_look(grad, name, m), value)
        else pill(one, src, 2, 1, L3_BAR_W, frac, grad, name, value)
        end
        x = x0 + (cw * zoom * (i % per))
        y = y0 + (ch * zoom * (i / per))
        l.concat(zoomed(one, zoom, x, y))
        l << { kind: :region, key: "mine_#{i}", x1: x.round, y1: y.round, x2: (x + (cw * zoom)).round, y2: (y + (ch * zoom)).round, label: tip || "#{name.capitalize}: #{value}" }
      end
    end
    (h - y0).ceil + 2
  end

  # How high count bars are at zoom, on as many rows as w needs.
  def self.battle_bars_h(count, zoom, w)
    per = ((w - 4) / (L6_BAR_CELL[0] * zoom)).floor
    per.positive? ? (count.to_f / per).ceil * L6_BAR_CELL[1] * zoom : Float::INFINITY
  end

  # The heights under a creature's floor line, and of one of the players along the top.
  def self.battle_under_h(bt) = battle_bar_h + (bt[:names] == false ? 0 : row_px) + 6
  # A creature's health bar: as high as the numbers in it.
  def self.battle_bar_h = row_px - 1
  # One of the players along the top: a name over a thin bar, and with hurt a line of injuries under it.
  def self.battle_member_h(hurt = false) = [row_px, text_mode? ? 0 : list_px(:battle).clamp(10, row_px + 8)].max + BATTLE_GROUP_BAR + 5 + (hurt ? row_px : 0)

  # Whether they have that line. Your group has it from the start, hurt or
  # not, so the creatures do not move when somebody is; with the room alone
  # it is there once one of your group is.
  def self.battle_group_hurt?(bt)
    bt.dig(:people, :hurt) == true && (bt.dig(:people, :group) == true || bt[:group].to_a.any? { |pc| pc.key?(:hurt) })
  end

  # A row of them, for what is sized before they are drawn.
  def self.battle_group_tall(bt) = bt[:group].nil? ? 0 : battle_member_h(battle_group_hurt?(bt)) + 2

  # Layers drawn at 0, 0, zoom times as large at x, y. Each edge is rounded for
  # itself, so what touched still does.
  def self.zoomed(layers, zoom, x, y)
    layers.map do |ly|
      x1, y1, x2, y2 = [x + (ly[:x] * zoom), y + (ly[:y] * zoom), x + ((ly[:x] + ly[:w]) * zoom), y + ((ly[:y] + ly[:h]) * zoom)]
      next ly.merge(x: x1.round(2), y: y1.round(2), w: (x2 - x1).round(2), h: (y2 - y1).round(2)) if ly[:kind] == :rectangle

      at = { x: [x1.round, 0].max, y: [y1.round, 0].max }
      at.merge!(w: [x2.round - at[:x], 1].max, h: [y2.round - at[:y], 1].max)
      at[:font_size] = (ly[:font_size] * zoom).round(2).clamp(*LABEL_PX) if ly[:font_size]
      ly.merge(at)
    end
  end

  # Your group along the top, or everyone: each one's statuses, name and health
  # over a thin bar, and under it where one of your group is hurt. In the
  # middle, or at the side chosen. Two rows of them where the creatures keep
  # enough room.
  # @return [Integer] the height they take
  # most: as many rows as that, for those under your doll.
  def self.battle_group_row(l, src, bt, w, h, top, most: nil)
    all = bt[:group]
    return 0 if all.nil? || w < 40

    hurt = battle_group_hurt?(bt)
    tall = battle_member_h(hurt)
    side = bt.dig(:people, :align)
    size = text_mode? ? 0 : list_px(:battle).clamp(10, row_px + 8)
    line = [row_px, size].max
    if all.empty?
      # Their place is kept while nobody is there, so nothing under it moves when somebody comes.
      # (The room's players, that is: your group alone has no row while you have none.)
      battle_plate(l, 4, top + ((line - row_px) / 2), w - 8, row_px, 'No players', align: { 'left' => :start, 'right' => :end }[side] || :center)
      label(l, 4, top + ((line - row_px) / 2), w - 8, row_px, 'No players', CAPTION, align: { 'left' => :start, 'right' => :end }[side] || :center, size: BODY_SIZE)
      return tall + 2
    end
    cols = ((w - 8) / wide_px(BATTLE_GROUP_CELL[0])).clamp(1, all.size)
    rows = [(all.size.to_f / cols).ceil, most || (cols == 1 || h - top - (tall * 2) >= 110 ? 2 : 1)].min
    wide = [(w - 8) / cols, wide_px(hurt ? BATTLE_GROUP_WIDE : BATTLE_GROUP_CELL[1])].min
    x0 = { 'left' => 4, 'right' => w - 4 - (wide * cols) + 10 }[side] || ((w - (wide * cols)) / 2) # (a cell ends 10 short of the next)
    shown = all.size > rows * cols ? (rows * cols) - 1 : all.size
    all.first(shown).each_with_index do |pc, i|
      battle_member(l, src, pc, bt, { x: x0 + (wide * (i % cols)), y: top + (tall * (i / cols)), w: wide - 10, line: line, size: size, n: i, hurt: hurt })
    end
    if shown < all.size
      battle_plate(l, x0 + (wide * (shown % cols)), top + (tall * (shown / cols)) + ((line - row_px) / 2), wide - 10, row_px, "+#{all.size - shown} more", align: :start)
      label(l, x0 + (wide * (shown % cols)), top + (tall * (shown / cols)) + ((line - row_px) / 2), wide - 10, row_px, "+#{all.size - shown} more", CAPTION, size: BODY_SIZE)
      x = x0 + (wide * (shown % cols))
      y = top + (tall * (shown / cols))
      l << { kind: :region, key: 'grp_more', x1: x, y1: y, x2: x + wide - 10, y2: y + line, label: clip("+#{all.size - shown} more: #{all.drop(shown).map { |pc| pc[:name] }.join(', ')}", 200) }
    end
    (tall * rows) + 2
  end

  # Your group under your doll and all that stands under it, where that is asked and the
  # column has the room for one of them at least: one under the other, as many as it holds.
  # The room's other players keep the top.
  # side: the column's left edge and width. foot: where what stands in it ends.
  # @return [Hash, nil] BATTLE's state with those left for the top, or nil where the group is not drawn here
  def self.battle_group_under(l, src, bt, side, foot, h)
    return nil unless side && foot && bt[:group] && bt.dig(:people, :align) == 'doll'

    ours, others = bt[:group].partition { |pc| pc[:group] != false }
    rows = (h - foot - 4) / battle_member_h(battle_group_hurt?(bt))
    return nil if rows < 1 || ours.empty?

    own = []
    battle_group_row(own, src, bt.merge(group: ours), side[1], h, foot + 2, most: rows)
    l.concat(shift(own.map { |ly| ly[:kind] == :region ? ly.merge(key: ly[:key].sub(/\A(grp|ghurt)_/, '\1_u')) : ly }, side[0], 0))
    top = bt.dig(:people, :room) ? others : others.select { |pc| pc[:unseen] } # (somebody hiding is told whoever the row is for)
    bt.merge(group: top.empty? ? nil : top)
  end

  # One of them. Those of your group whose injuries are shown (pc[:marks]) have
  # every status before the name, as many as leave it room: the tip has them all.
  def self.battle_member(l, src, pc, bt, at)
    x, y, w = at.values_at(:x, :y, :w)
    ty = y + ((at[:line] - row_px) / 2)
    battle_plate_box(l, x, y, w, battle_member_h(at[:hurt]))
    says = pc[:away] ? 'away' : battle_hp(pc[:hp], bt[:health])
    marks = pc[:marks] || (pc[:badge] ? [{ icon: pc[:badge], lich: pc[:lich] }] : [])
    status = (pc[:marks] ? marks.map { |mk| mk[:name].to_s.downcase } : [pc[:status].to_s]).reject(&:empty?).uniq.join(', ')
    nx = x
    if at[:size].positive? && marks.any?
      marks.first(((w - 96) / (at[:size] + 2)).clamp(1, BATTLE_GROUP_MARKS)).each do |mk|
        icon(l, src, mk[:icon], nx, y + ((at[:line] - at[:size]) / 2), at[:size], lich: mk[:lich])
        nx += at[:size] + 2
      end
      nx += 1
    end
    sw = says ? text_w(says, BODY_SIZE).ceil + 2 : 0
    sw = 0 if x + w - nx - sw - 4 < 40 # no room beside the name: its bar and tip still say it
    room = [x + w - nx - (sw.zero? ? 0 : sw + 4), 8].max
    name = clip_w(pc[:name], room, BODY_SIZE)
    label(l, nx, ty, room, row_px, name, pc[:away] || pc[:unseen] ? CAPTION : (bt.dig(:people, :room) && pc[:group] ? GOLD : VALUE), size: BODY_SIZE, strong: true)
    left = room - text_w(name, BODY_SIZE, strong: true).ceil - 5
    worded = text_mode? && !status.empty? && left >= 16
    label(l, nx + room - left, ty, left, row_px, clip_w(status, left, BODY_SIZE), status_text, size: BODY_SIZE) if worded
    label(l, x + w - sw, ty, sw, row_px, says, pc[:away] ? CAPTION : VALUE, align: :end, size: BODY_SIZE) if sw.positive?
    by = y + at[:line] + 1
    if pc[:hp]
      frac = pc[:hp][0].to_f / pc[:hp][1]
      l << { kind: :rectangle, mode: :fill, x: x, y: by, w: w, h: BATTLE_GROUP_BAR, color: track }
      l << { kind: :rectangle, mode: :fill, x: x, y: by, w: (w * frac).round(1), h: BATTLE_GROUP_BAR, color: hp_color(frac) } if frac.positive?
    end
    # It begins as the words on it do, so a screen reader says them once.
    tip = [pc[:name], (status if worded), (says if sw.positive?)].compact.join(' ')
    more = [(status unless worded || status.empty?), ("#{pc[:hp].join('/')} health" if pc[:hp] && !(sw.positive? && says.include?(pc[:hp].join('/')))), ('not in the room' if pc[:away]),
            ('in your group' unless pc[:group] == false), ('no injuries' if at[:hurt] && pc[:hurt] && pc[:hurt].empty?)].compact
    tip += " - #{more.join(', ')}" unless more.empty?
    l << { kind: :region, key: "grp_#{at[:n]}", x1: x, y1: y, x2: x + w, y2: by + BATTLE_GROUP_BAR, label: clip(tip, 200) }
    battle_member_hurt(l, pc, { x: x, y: by + BATTLE_GROUP_BAR + 1, w: w, n: at[:n], take: bt[:transfer] && !pc[:away] }) if at[:hurt]
  end

  # Where one of your group is hurt, in words under their bar: the wounds, then
  # the scars, the worst first, each in the color the doll gives its rank.
  # Those there is no room for are a number; the tip says them all.
  # at[:take]: you are an Empath, and a click on one takes it over (TRANSFER); each is then a button of its own.
  def self.battle_member_hurt(l, pc, at)
    items = battle_hurt_items(pc[:hurt])
    return if items.empty?

    x, y, w = at.values_at(:x, :y, :w)
    texts = items.each_with_index.map { |it, i| i == items.size - 1 ? it[0] : "#{it[0]}, " }
    wides = texts.map { |t| text_w(t, BODY_SIZE).ceil }
    shown = items.size
    shown -= 1 while shown.positive? && wides.first(shown).sum + (shown == items.size ? 0 : text_w("+#{items.size - shown}", BODY_SIZE).ceil + 2) > w
    cx = x
    items.first(shown).each_with_index do |(_, _, kind, rank), i|
      ink = if mono? then kind == :scar ? CAPTION : VALUE
            else badge_colors(kind, rank)[0]
            end
      label(l, cx, y, wides[i] + 2, row_px, texts[i], ink, size: BODY_SIZE)
      cx += wides[i]
    end
    taken = at[:take] && pc[:name].to_s.match?(/\A[A-Z][a-z]+\z/) ? items.first(shown).each_index.select { |i| BATTLE_TRANSFERS.include?(items[i][4]) } : []
    rest = items.size - shown
    label(l, cx, y, [x + w - cx, 8].max, row_px, clip_w(shown.zero? ? "#{rest} #{rest == 1 ? 'injury' : 'injuries'}" : "+#{rest}", [x + w - cx, 8].max, BODY_SIZE), CAPTION, size: BODY_SIZE) if rest.positive?
    l << { kind: :region, key: "ghurt_#{at[:n]}", x1: x, y1: y, x2: x + w, y2: y + row_px, label: clip("#{pc[:name]} is hurt: #{items.map { |it| it[1] }.join(', ')}", 200) }
    # Over that: each wound you can take over, as wide as its words.
    taken.each do |i|
      from = x + wides.first(i).sum
      l << { kind: :region, key: "gx_#{pc[:name]}_#{items[i][4]}", x1: from, y1: y, x2: from + wides[i], y2: y + row_px, activates: true,
             label: "transfer #{pc[:name]} #{BODY[items[i][4]][0]} - #{items[i][1]}" }
    end
  end

  # Injuries ({ area => [wound, scar] }) as [short words, long words, :wound or
  # :scar, rank, area]: the wounds, then the scars, each lot the worst first. A wound
  # takes the place of the scar under it, as on the doll; the long words have both.
  def self.battle_hurt_items(hurt)
    items = (hurt || {}).filter_map do |area, (wound, scar)|
      short = BATTLE_AREAS[area] or next
      long = BODY[area][0]
      if wound.to_i.positive? then ["#{short} #{wound}", "#{long} wound #{wound}#{" over scar #{scar}" if scar.to_i.positive?}", :wound, wound.to_i, area]
      elsif scar.to_i.positive? then ["#{short} scar #{scar}", "#{long} scar #{scar}", :scar, scar.to_i, area]
      end
    end
    items.each_with_index.sort_by { |(_, _, kind, rank), i| [kind == :wound ? 0 : 1, -rank, i] }.map(&:first)
  end

  # The room's hazards before the creatures, at the end you are at: small
  # pictures one over the other, each with its name under it (x2 for two of a
  # kind), the last on the creatures' floor line. Those the height has no room
  # for start another stack, as far as the hazards' share of the width goes;
  # the rest are a number over the last stack. Drawn from 0: the caller puts
  # them at their end (at[:left]: the left one, so the first stack is the leftmost).
  # alone: there are no creatures to leave room for.
  # @return [Integer] how much of the width they take
  def self.battle_hazards(l, src, names, bt, at, alone: false)
    return 0 if names.empty? || (!alone && at[:w] < 48) # the creatures come first

    most = [alone ? at[:w] - 8 : (at[:w] * BATTLE_HAZARDS).floor, 16].max
    pics = src[:pics] && !text_mode? ? true : false
    size = pics ? [(at[:tall] * BATTLE_HAZARD_GROW).round, BATTLE_HAZARD_MOST].min : 0
    wide = [most, [size + 8, wide_px(BATTLE_SLOT_TEXT)].max].min
    size = [size, wide - 4].min
    says = names.map { |name, count| battle_hazard_says(name, count, bt, wide) }
    line = battle_bar_h + 1
    tall = size + 5 + ([says.map(&:size).max, 1].max * line)
    rows = [1 + ((at[:floor] - size - at[:top]) / tall), 1].max
    cols = (names.size.to_f / rows).ceil.clamp(1, [most / wide, 1].max)
    slots = rows * cols
    starts = ->(count) { at[:floor] - size - (tall * (count - 1)) } # where a stack of so many starts
    shown = [names.size, slots].min
    # The number of the rest has the room over the last stack, or else that stack's top place.
    shown -= 1 if names.size > slots && slots > 1 && starts.(rows) - row_px - 1 < at[:top]
    stacks = names.first(shown).each_slice(rows).to_a
    cols = stacks.size
    stacks.each_with_index do |stack, c|
      x = 2 + (wide * (at[:left] ? c : cols - 1 - c))
      stack.each_with_index do |(name, count), r|
        i = (c * rows) + r
        battle_hazard(l, src, [name, count, says[i], i], { x: x, y: starts.(stack.size - r), w: wide, size: size, tall: tall, pics: pics })
      end
    end
    battle_hazards_more(l, names.drop(shown), { x: at[:left] ? 2 + (wide * (cols - 1)) : 2, y: [starts.(stacks.last.size) - row_px - 1, at[:top]].max, w: wide })
    [(wide * cols) + 4, at[:w]].min
  end

  # Those there is no place for, as a number: their names in its tip.
  def self.battle_hazards_more(l, rest, at)
    more = rest.sum(&:last)
    return unless more.positive?

    says = ["+#{more} more #{more == 1 ? 'hazard' : 'hazards'}", "+#{more} more"].find { |text| text_w(text, BODY_SIZE) <= at[:w] - 2 } || "+#{more}"
    battle_plate(l, at[:x], at[:y], at[:w], row_px, says)
    label(l, at[:x], at[:y], at[:w], row_px, says, CAPTION, align: :center, size: BODY_SIZE)
    l << { kind: :region, key: 'haz_more', x1: at[:x], y1: at[:y], x2: at[:x] + at[:w], y2: at[:y] + row_px, label: clip("+#{more} more #{more == 1 ? 'hazard' : 'hazards'}: #{rest.map(&:first).join(', ')}", 200) }
  end

  # A hazard's name in the lines its stack has room for: all of it on two, or
  # its last words on one; without names only how many there are.
  def self.battle_hazard_says(name, count, bt, wide)
    full = "#{name[0].to_s.upcase}#{name[1..]}#{" x#{count}" if count > 1}"
    return count > 1 ? ["x#{count}"] : [] unless bt[:names] != false || text_mode?

    lines = wrap_words(full, wide - 6, BODY_SIZE)
    lines.size > (bt[:names] == false ? 1 : 2) ? [hazard_plate_name(name, count, wide)] : lines
  end

  # One of them (its name, how many, its lines, its number) in its place of the stack.
  def self.battle_hazard(l, src, hazard, at)
    name, count, says, i = hazard
    x, y, wide, size = at.values_at(:x, :y, :w, :size)
    l << { kind: :image, x: x + ((wide - size) / 2), y: y, w: size, h: size, **hazard_corner_image(src, hazard_arts(name)) } if at[:pics]
    says.each_with_index do |t, k|
      battle_plate(l, x, y + size + 3 + ((battle_bar_h + 1) * k), wide, row_px, clip_w(t, wide - 2, BODY_SIZE))
      label(l, x, y + size + 3 + ((battle_bar_h + 1) * k), wide, row_px, clip_w(t, wide - 2, BODY_SIZE), VALUE, align: :center, size: BODY_SIZE)
    end
    full = "#{name[0].to_s.upcase}#{name[1..]}#{" x#{count}" if count > 1}"
    l << { kind: :region, key: "tip_haz_#{i}", x1: x, y1: y, x2: x + wide, y2: y + at[:tall] - 1, label: clip("#{full} (hazard)", 200) }
  end

  # HAZARDS' test, here: every picture there is, by name, in the creatures' place until it is over.
  def self.battle_hazard_test(l, src, w, h, top)
    names = hazard_test_arts.map { |art| hazard_test_name(art) }
    places = src[:pics] && !text_mode? ? hazard_test_places({ size: HAZARD_CORNER_SIZE.last }, w, h - top) : []
    if places.empty?
      wrap_words(names.join(', '), [w - 8, 8].max, BODY_SIZE).first([(h - top) / row_px, 1].max)
                                                             .each_with_index { |t, i| label(l, 4, top + (row_px * i), w - 8, row_px, t, VALUE, size: BODY_SIZE) }
      return
    end
    wide = places.size > 1 ? [places[1][1] - places[0][1], places[0][3]].max : places[0][3] # a name has the gap beside its picture too
    places.each_with_index do |(art, x, y, size), i|
      l << { kind: :image, x: x, y: y + top, w: size, h: size, **hazard_corner_image(src, [art]) }
      hazard_plate(l, names[i], [x - ((wide - size) / 2), 0].max, y + top + size - row_px, wide)
      l << { kind: :region, key: "tip_haz_#{i}", x1: x, y1: y + top, x2: x + size, y2: y + top + size, label: "#{names[i]} (hazard)" }
    end
  end

  # One creature, in its place at, without the damage.
  # @return [Hash] its layers, the region last; where its picture is (box), and after which layer (pic)
  def self.battle_creature(src, cr, bt, at)
    l = []
    mid = at[:x] + (at[:w] / 2)
    box, pic, skin = text_mode? ? battle_words(l, cr, at) : battle_picture(l, src, cr, at, mid)
    battle_spot(cr[:id], at, box) unless bt[:whole]
    battle_under(l, cr, bt, at)
    tip = "#{cr[:target] ? 'your target:' : 'target'} #{cr[:full] || cr[:name]}"
    if cr[:dead] # (one left where it stood: a click loots it)
      l << { kind: :region, key: bt[:test] ? "battle_#{cr[:id]}" : "dead_#{cr[:id]}", x1: at[:x], y1: at[:top], x2: at[:x] + at[:w], y2: at[:h], label: clip("dead: loot #{cr[:full] || cr[:name]}", 200), activates: !bt[:test] }
      # Over its head: LOOT, which a click anywhere on it does, and SKIN, which a click on its own picture does.
      more = skin && [{ kind: :region, key: bt[:test] ? "battle_skin_#{cr[:id]}" : "skin_#{cr[:id]}", x1: skin[0], y1: skin[1], x2: skin[0] + skin[2], y2: skin[1] + skin[2],
                        label: clip("skin #{cr[:full] || cr[:name]}", 200), activates: !bt[:test] }]
      return { id: cr[:id], hp: nil, layers: l, box: box, pic: pic, more: more }
    end
    if cr[:relic]
      # (the simple page reads the seconds from under it already)
      left = ", in #{cr[:rises]} #{cr[:rises] == 1 ? 'second' : 'seconds'}" if cr[:rises] && !bt[:whole]
      tip = "#{cr[:full]}: smash it before the lich rises again#{left}"
    end
    says = (cr[:statuses] || []).map { |s| s.to_s.tr('_', ' ') }.join(', ')
    tip += " - #{says}" unless says.empty?
    tip += " - #{cr[:hp][0]}/#{cr[:hp][1]} health" if cr[:hp]
    key = bt[:test] || cr[:relic] ? "battle_#{cr[:id]}" : "tgt_#{cr[:id]}"
    l << { kind: :region, key: key, x1: at[:x], y1: at[:top], x2: at[:x] + at[:w], y2: at[:h], label: clip(tip, 200), activates: !(bt[:test] || cr[:relic]) }
    { id: cr[:id], hp: cr[:hp], layers: l, box: box, pic: pic }
  end

  BATTLE_SPOTS = 60 # creatures whose place is remembered

  # Where a creature was last drawn, kept after it is gone: what a search of it
  # gave shows there (across, its width, the top of its picture).
  def self.battle_spot(id, at, box)
    spots = (@battle_spots ||= {})
    spots.delete(id.to_s)
    spots[id.to_s] = [at[:x], at[:w], box ? box[1] : at[:top]].freeze
    spots.shift while spots.size > BATTLE_SPOTS
  end

  # The creatures onto the part, each with its damage: the red over its
  # picture, the numbers over all of it but the region.
  def self.battle_effects(l, line, hits, top, spare)
    plan = battle_plan(line.to_h { |one| [one[:id], (hits[one[:id]] || []).last(8)] }, line.select { |one| one[:pic] }.map { |one| one[:id] }, spare)
    line.each do |one|
      *layers, region = one[:layers]
      reds = (plan[:reds][one[:id]] || []).map do |ms|
        layers[one[:pic]].slice(:x, :y, :w, :h, :src).merge(kind: :image, opacity: 0.8, tint: rgb(255, 70, 60), shown_from: ms, shown_until: ms + BATTLE_FLASH_MS)
      end
      layers.insert(one[:pic] + 1, *reds) if reds.any?
      l.concat(layers)
      battle_hits(l, plan[:hits][one[:id]] || [], one[:box], top, plan, one[:hp])
      l << region
      l.concat(one[:more]) if one[:more] # (over its region: a click there is its own)
    end
  end

  # How much of the damage is drawn: a part holds only so many layers, and the
  # creatures come first. With many hits up at once the numbers rise in fewer
  # steps, then have one shadow, not two; then only the newest are drawn.
  # hits: by creature; pictured: those that can turn red; spare: the layers there are.
  # @return [Hash] steps and shadows of each number, the hits and the reds to draw, by creature
  def self.battle_plan(hits, pictured, spare)
    count = hits.sum { |_, each| each.size }
    reds = pictured.flat_map { |id| battle_flashes(hits[id] || []).map { |ms| [id, ms] } }.sort_by { |_, ms| -ms }
    reds = reds.first(spare) if reds.size > spare
    left = spare - reds.size
    reds = reds.group_by(&:first).transform_values { |each| each.map(&:last).sort }
    most = battle_steps(count)
    looks = [most, 4, 1].uniq.select { |steps| steps <= most }.map { |steps| [steps, 2] } << [1, 1]
    steps, shadows = looks.find { |n, dark| count * n * (1 + dark) <= left } || [1, 1]
    if count * steps * (1 + shadows) > left
      hits = hits.values.flatten(1).sort_by { |hit| [hit[:at], hit[:n]] }.last(left / 2).group_by { |hit| hit[:id] }
    end
    { steps: steps, shadows: shadows, hits: hits, reds: reds }
  end

  # Its picture on the floor, its shadow, and its statuses over its head.
  # @return [Array(Array, Integer)] where the picture is, and which layer (nil with none)
  def self.battle_picture(l, src, cr, at, mid)
    art = cr[:art] && BattleArt.all[cr[:art]] ? cr[:art] : nil
    shade = UnknownArt.image(src, cr[:shape], left: at[:left]) if cr[:shape] && !art
    _, iw, ih = art ? BattleArt.all[art] : shade || [nil, 1, 1]
    up = !cr[:dead] && (cr[:statuses] || []).any? { |s| BATTLE_UP.include?(s.to_s) }
    room = (at[:wide] || at[:w]) - 4 # (in the fixed formation a place can be narrower than its picture)
    ph = (art && cr[:like] ? battle_like(cr[:like], at[:tall], room) : at[:tall] * (art || shade ? cr[:grow] || 1.0 : 0.45)) * (up ? 0.88 : 1.0)
    pw = ph * iw / ih
    ph, pw = ph * room / pw, room if pw > room
    ph = [ph.round, 8].max
    pw = [pw.round, 8].max
    x = [mid - (pw / 2), 0].max
    y = [at[:floor] - ph - (up ? (at[:tall] * 0.12).round : 0), at[:top]].max
    if src[:dot]
      sh = [(pw * 0.13).round, 6].max
      sy = at[:floor] + [sh / 2, 2].min - sh # under a large picture it lies on the floor line, clear of the health bar
      l << { kind: :image, src: src[:dot], x: [mid - (pw * 0.42).round, 0].max, y: [sy, 0].max, w: (pw * 0.84).round, h: sh, tint: rgb(0, 0, 0), opacity: cr[:dead] ? 0.25 : 0.55 }
      if cr[:target] && !cr[:dead]
        l << { kind: :marker, shape: :ring, x: [mid - (pw * 0.46).round, 0].max, y: [sy - 1, 0].max, w: (pw * 0.92).round, h: sh + 2, line_width: 2,
               color: mono? ? MONO_INK : GOLD }
      end
    end
    pic = if art then { src: BattleArt.url(src, art, left: at[:left]) }
          elsif shade then { src: shade[0] }
          elsif src[:pics] then StatusArt.image(src, 'creature')
          end
    l << { kind: :image, x: x, y: y, w: pw, h: ph, opacity: cr[:dead] ? BATTLE_DEAD_FADE : 1.0, **pic } if pic
    layer = l.size - 1 if pic
    skin = cr[:dead] ? battle_dead_pair(l, src, at, mid, y) : nil
    battle_badges(l, src, cr, at, mid, y) unless skin
    [[x, y, pw, ph], layer, skin]
  end

  # Its share of the height another creature would have in the same place.
  def self.battle_like(like, tall, room)
    _, iw, ih = BattleArt.all[like[:art]] || [nil, 1, 1]
    [tall * like[:grow], room * ih / iw.to_f].min * like[:share]
  end

  # Over a dead one's head, in place of its statuses: the hotbar's LOOT and SKIN pictures, side by
  # side. nil where those pictures are not to be had (the dead mark stands there, then).
  # @return [Array, nil] where SKIN is: x, y and its size
  def self.battle_dead_pair(l, src, at, mid, head)
    loot, skin = %w[loot skin].map { |drawn| src[:pics] && HotArt.url(src, drawn, gray: mono?) }
    return nil unless loot && skin
    room_h = head - at[:top] - 1
    size, per, = creature_badge_fit(2, at[:px], at[:w] - 4, room_h)
    size = size.clamp(1, [room_h, 1].max)
    return nil if per < 2 || size < 8

    x = mid - size - 1
    y = [head - 3 - size, at[:top]].max
    l << { kind: :image, src: loot, x: x, y: y, w: size, h: size }
    l << { kind: :image, src: skin, x: x + size + 2, y: y, w: size, h: size }
    [x + size + 2, y, size]
  end

  # Its statuses, in the middle over its head: as large as chosen while they
  # fit, on as many lines as there is room for.
  def self.battle_badges(l, src, cr, at, mid, head)
    all = cr[:dead] ? creature_marks(%w[dead]) : cr[:badges] || []
    return if all.empty?

    room_h = head - at[:top] - 1
    size, per, _, keep = creature_badge_fit(all.size, at[:px], at[:w] - 4, room_h)
    size = size.clamp(1, [room_h, 1].max)
    places = keep < all.size ? keep + 1 : keep # the last one says how many are left off
    return if per.zero? || places.zero?

    lines = (places + per - 1) / per
    liches = cr[:dead] ? creature_liches(%w[dead]) : cr[:badge_lich] || []
    places.times do |j|
      row = j / per
      across = row < lines - 1 ? per : places - (per * (lines - 1))
      x = mid - (((size + 1) * across) / 2) + ((size + 1) * (j % per))
      y = [head - 2 - ((size + 1) * (lines - row)), at[:top]].max
      if j < keep then icon(l, src, all[j], x, y, size, lich: liches[j])
      else label(l, x, y + ((size - row_px) / 2.0).floor.clamp(0, 99), size + 10, row_px - 1, "+#{all.size - keep}", status_text, size: BODY_SIZE, strong: true)
      end
    end
  end

  # Text only: its statuses in words, the last line just over its health.
  def self.battle_words(l, cr, at)
    says = cr[:dead] ? '' : (cr[:statuses] || []).map { |s| s.to_s.tr('_', ' ') }.join(', ') # (dead is said under it)
    lines = says.empty? ? [] : wrap_words(says, at[:w] - 8, BODY_SIZE).first([(at[:floor] - at[:top]) / row_px, 0].max)
    y = at[:floor] - (row_px * lines.size) - 2
    lines.each_with_index do |t, i|
      battle_plate(l, at[:x] + 2, y + (row_px * i), at[:w] - 4, row_px, t)
      label(l, at[:x] + 2, y + (row_px * i), at[:w] - 4, row_px, t, status_text, align: :center, size: BODY_SIZE)
    end
    high = (at[:floor] - at[:top]).clamp(16, 70) # the damage rises just over them
    [[at[:x] + 4, at[:floor] - high, at[:w] - 8, high], nil]
  end

  # Its health as a bar with the numbers in it, and its name under that.
  def self.battle_under(l, cr, bt, at)
    y = at[:floor] + 3
    high = battle_bar_h
    if cr[:dead]
      battle_plate(l, at[:x], y, at[:w], high, 'dead')
      label(l, at[:x], y, at[:w], high, 'dead', CAPTION, align: :center, size: BODY_SIZE)
    elsif cr[:rises]
      battle_plate(l, at[:x], y, at[:w], high, battle_rises(cr[:rises], at[:w] - 2))
      label(l, at[:x], y, at[:w], high, battle_rises(cr[:rises], at[:w] - 2), cr[:rises].to_i.between?(1, 10) ? GOLD : VALUE, align: :center, size: BODY_SIZE)
    elsif cr[:hp] && cr[:hp][1].to_i.positive?
      wide = [at[:w] - 8, 150].min
      battle_health(l, at[:x] + ((at[:w] - wide) / 2), y, wide, (cr[:hp][0].to_f / cr[:hp][1]).clamp(0.0, 1.0), battle_hp(cr[:hp], bt[:health]).to_s)
    end
    return if bt[:names] == false

    mine = cr[:target] == true && !cr[:dead]
    battle_plate(l, at[:x], y + high + 1, at[:w], row_px, battle_name(cr[:name], at[:w] - 6), strong: mine)
    label(l, at[:x], y + high + 1, at[:w], row_px, battle_name(cr[:name], at[:w] - 6), cr[:dead] ? CAPTION : (mine ? GOLD : VALUE), align: :center, size: BODY_SIZE, strong: mine)
  end

  # A health bar w wide with says in its middle: dark on the fill, light past
  # it. Numbers too long for it are smaller, then the percent alone, then nothing.
  def self.battle_health(l, x, y, w, frac, says)
    high = battle_bar_h
    need = text_w(says, BODY_SIZE)
    size = need > w - 4 ? [(BODY_SIZE * (w - 4) / need).round(2), 9 / font_scale].max : BODY_SIZE
    says = "#{(frac * 100).round}%" if text_w(says, size) > w - 2 # a narrow place: the percent says it shorter
    says = '' if text_w(says, size) > w - 2 # no room for that either: the bar alone
    cw = text_w('0', size)
    tx = x + ((w - (cw * says.length)) / 2.0)
    fill = w * frac
    fill = bar_edge(x + fill, [[tx, says.length, cw]]) - x if frac.positive? && frac < 1
    fill = fill.round(1).clamp(0, w)
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: high, color: track }
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: fill, h: high, color: hp_color(frac) } if fill.positive?
    split_label(l, tx, y, high, says, x + fill, size, cw)
  end

  # The seconds until a lich rises, in the most words its place has room for: the number is never what is cut off.
  def self.battle_rises(secs, width)
    ["rises in #{secs}s", "in #{secs}s"].find { |says| text_w(says, BODY_SIZE) <= width } || "#{secs}s"
  end

  # How many steps a number rises in, at most: fewer with many up at once.
  def self.battle_steps(count)
    return 1 unless rt_clock?

    count > 12 ? 1 : (count > 5 ? 4 : BATTLE_HIT_STEPS)
  end

  # When a creature turns red (battle_red?).
  def self.battle_flashes(hits) = rt_clock? ? hits.filter_map { |hit| hit[:at] if hit[:red] } : []

  # The damage, on its body: each number rises and is gone, by the browser's
  # clock, so the page is not drawn again for it. A larger share of its health
  # is a larger number; several at once stand beside each other. plan: battle_plan.
  # ms: how long a number is up. ink: its color. grow: how many times the size.
  # within: [x, width] it stays inside (a number too wide for that is as large as fits).
  def self.battle_hits(l, hits, box, top, plan, health, ms: BATTLE_HIT_MS, ink: BATTLE_INK, grow: 1, within: nil)
    x, y, w, h = box
    steps = plan[:steps]
    hits.each do |hit|
      text = hit[:amount].to_s
      share = health && health[1].to_i.positive? ? hit[:amount] * 4.0 / health[1] : hit[:amount] / 150.0
      # (grown, each has a height of its own, three down the body: no larger than leaves them apart)
      size = ((15 + (15 * share.clamp(0.0, 1.0))) * grow).clamp(10, [h * (grow > 1 ? 0.32 : 0.45), 10].max).round
      tw = text_w(text, size, strong: true).ceil + 4
      if within && tw > within[1]
        size = [(size * (within[1] - 4.0) / tw).floor, 10].max
        tw = [text_w(text, size, strong: true).ceil + 4, within[1]].min
      end
      th = (size * font_scale * 1.2).ceil
      side = [0, 0.26, -0.26][hit[:n] % 3]
      cx = [x + (w / 2) + (w * side).round - (tw / 2), 0].max
      cx = cx.clamp(within[0], [within[0] + within[1] - tw, within[0]].max) if within
      from = y + (h * 0.42).round
      rise = h * BATTLE_HIT_RISE
      if grow > 1 # so large, each has a height of its own down the body and rises little: they would cover each other
        from = y + (h * [0.5, 0.8, 0.2][(hit[:lane] || hit[:n]) % 3]).round - (th / 2)
        rise = [rise, th * 0.15].min
      end
      steps.times do |k|
        done = steps == 1 ? 0.5 : k / (steps - 1.0)
        cy = [from - (rise * (1 - ((1 - done)**2))).round, top].max
        solid = steps > 4 && k >= steps - 2 ? [0.7, 0.35][k - steps + 2] : 1.0
        clock = battle_clock(hit[:at], k, steps, ms)
        [[-1, 1, rgb(0, 0, 0, solid)], [1, 1, rgb(0, 0, 0, solid)], [0, 0, ink.merge(a: solid)]].last(1 + plan[:shadows]).each do |dx, dy, color|
          label(l, [cx + dx, 0].max, cy + dy, tw, th, text, color, align: :center, size: size, strong: true)
          l.last.merge!(clock)
        end
      end
    end
  end

  # The step's times: quick ones at first, the last whole one stays to be read, then two short ones as it fades.
  def self.battle_clock(at, step, steps, ms = BATTLE_HIT_MS)
    return {} unless rt_clock?
    return { shown_from: at, shown_until: at + ms } if steps == 1

    ends = if steps > 4 then Array.new(steps - 3) { |i| 60 * (i + 1) } + [ms - 240, ms - 120, ms]
           else Array.new(steps - 1) { |i| 90 * (i + 1) } + [ms]
           end
    { shown_from: at + (step.zero? ? 0 : ends[step - 1]), shown_until: at + ends[step] }
  end
end
