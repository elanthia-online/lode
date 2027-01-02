# What the Battle part shows: who is there, and the damage as it lands.

module Lode
  @battle_kinds = nil # looked up again with new pictures
  BATTLE_HEARS = 'lode_battle'.freeze
  BATTLE_HIT_GAP = 130 # milliseconds between the numbers of hits that land together
  BATTLE_TEST_SECONDS = 8 # for each set of creatures in the test
  BATTLE_TEST_SET = 5

  def self.battle_lock = (@battle_lock ||= Mutex.new)
  def self.battle_now = (Time.now.to_f * 1000).round

  # Hears Lich's combat tracker while the part shows, and only then. The
  # tracker is one switch for every script, so it is turned on and never off.
  def self.battle_tick(events)
    relic_tick(events, part_read?(model && model[:l6], 'battle'))
    shown = part_shown?(model && model[:l6], 'battle')
    battle_you_tick(events, shown)
    acts_tick(events)
    loot_tick(events)
    return if shown == (@battle_heard == true)
    return @battle_heard = shown unless defined?(Lich::Gemstone::Combat::Tracker)

    tracker = Lich::Gemstone::Combat::Tracker
    if shown
      tracker.on(:damage, name: BATTLE_HEARS) { |_topic, data| Lode.battle_hit(events, data) }
      tracker.enable! unless tracker.enabled?
    else
      tracker.off(BATTLE_HEARS)
    end
    @battle_heard = shown
  end

  def self.battle_stop
    relic_stop
    acts_stop
    loot_stop
    Lich::Gemstone::Combat::Tracker.off(BATTLE_HEARS) if @battle_heard && defined?(Lich::Gemstone::Combat::Tracker)
    @battle_heard = nil
  end

  # From the tracker's own thread: a hit is only noted here, and one redraw asked for.
  def self.battle_hit(events, data)
    amount = data[:amount].to_i
    return unless amount.positive? && data[:id]

    battle_lock.synchronize do
      id = data[:id].to_s
      list = (@battle_hits ||= [])
      now = battle_now
      list.reject! { |hit| hit[:at] + BATTLE_HIT_MS <= now }
      last = list.reverse_each.find { |hit| hit[:id] == id }
      @battle_n = @battle_n.to_i + 1
      at = [now, last ? last[:at] + BATTLE_HIT_GAP : 0].max
      list << { id: id, n: @battle_n, amount: amount, at: at, red: battle_red?(id, at, now) }.freeze
      events << [:battle] unless @battle_due
      @battle_due = true
    end
  end

  # Whether a creature turns red at a hit: not again within BATTLE_FLASH_REST.
  # Settled once, as the hit lands; the numbers on the page come and go.
  def self.battle_red?(id, at, now)
    reds = (@battle_reds ||= {})
    reds.reject! { |_, was| was + BATTLE_FLASH_REST <= now }
    return false if reds[id] && at - reds[id] < BATTLE_FLASH_REST

    reds[id] = at
    true
  end

  # The hits still up, by creature.
  def self.battle_hits_now
    now = battle_now
    battle_lock.synchronize do
      @battle_due = false
      (@battle_hits ||= []).reject! { |hit| hit[:at] + BATTLE_HIT_MS <= now }
      @battle_hits.group_by { |hit| hit[:id] }
    end
  end

  # --- the damage you take -------------------------------------------------------
  # The tracker tells of creatures only, so a hit on you is your own health
  # falling: whatever took it, and as much as it fell since the last look.
  def self.battle_you_tick(events, shown)
    hp = (Char.health.to_i rescue nil)
    was = @battle_you_hp
    @battle_you_hp = hp
    return unless shown && was && hp && hp < was && battle_you_wanted?

    battle_lock.synchronize do
      list = (@battle_you_hits ||= [])
      now = battle_now
      list.reject! { |hit| hit[:at] + BATTLE_YOU_MS <= now }
      @battle_n = @battle_n.to_i + 1
      at = [now, list.last ? list.last[:at] + BATTLE_HIT_GAP : 0].max
      # (lane: its turn among your own, which are drawn one under the other; n counts the creatures' too)
      @battle_you_lane = (@battle_you_lane.to_i + 1) % 3
      list << { id: BATTLE_YOU, n: @battle_n, lane: @battle_you_lane, amount: was - hp, at: at, red: battle_red?(BATTLE_YOU, at, now) }.freeze
      events << [:battle] unless @battle_due
      @battle_due = true
    end
  end

  # Whether the damage you take is drawn at all: your doll is asked for, and its numbers are on.
  # Where it is not, your health falling keeps nothing and draws nothing again.
  def self.battle_you_wanted?
    BATTLE_DOLL_SIDES.key?(settings['battle-doll']) && settings['battle-doll'] != 'off' && settings['battle-doll-hits'] != false && !simple?
  end

  # The hits on you still up.
  def self.battle_you_hits_now
    now = battle_now
    battle_lock.synchronize do
      (@battle_you_hits ||= []).reject! { |hit| hit[:at] + BATTLE_YOU_MS <= now }
      @battle_you_hits.dup
    end
  end

  # --- a lich's phylactery ----------------------------------------------------------
  # It stays behind when the lich falls and has to be smashed before the lich
  # rises again. The game sends it as an item and LOOK says nothing of its state,
  # so the blows are counted: each tells how hard it was, and the last that the
  # barrier is gone.
  RELIC_HEARS = 'lode_phylactery'.freeze
  RELIC_FIRST = 100 # its place among Lich's hooks: ahead of the filters, which hide a lich's fall with the rest of the fight
  RELIC_NAME = 'gnarled bone phylactery'.freeze # a lich's own; players carry others with the same noun
  RELIC_ID = /<a exist="(\d+)" noun="phylactery">[^<]*#{RELIC_NAME}<\/a>/
  RELIC_LICH = /<a exist="(\d+)" noun="lich">/
  # A lich that lost an arm falls without grasping at it: the line names only the lich.
  RELIC_FALLS = %r{eyes as (?:<pushBold/>)?<a exist="(\d+)" noun="lich">[^<]*</a>(?:<popBold/>)? collapses to the}
  RELIC_ART = 'gnarled_bone_phylactery'.freeze # and _2, _3 and _4 as it breaks
  RELIC_SAYS = ['whole', 'barrier cracked', 'barrier nearly gone', 'breaking'].freeze
  RELIC_LAST_MS = 1500 # how long the broken one stays up: the game takes it away at once
  RELIC_RISES_MS = 30_500 # from the lich's fall until it rises: 30.5 to 30.8 seconds in the logs
  RELIC_LATE_MS = 3000 # how far a fall and its phylactery's coming to the ground may be apart
  RELIC_MOST = 20

  # Listens while BATTLE is read: while it shows, and while it is open on the
  # simple page behind another tab. (The combat tracker above goes by shown alone.)
  def self.relic_tick(events, read)
    return if read == (@relic_heard == true)

    read ? relic_start(events) : relic_stop
  end

  # Only listens: every line goes on as it came, whatever happens in here.
  def self.relic_start(events)
    @relic_heard = true
    hook = proc do |text|
      relic_hear(text, events) rescue nil # an error here must not cost a line of the game
      text
    end
    DownstreamHook.add(RELIC_HEARS, hook, priority: RELIC_FIRST, persist: false)
  rescue StandardError
    nil
  end

  def self.relic_stop
    @relic_heard = nil
    DownstreamHook.remove(RELIC_HEARS) rescue nil
  end

  def self.relic_hear(text, events)
    text = text.to_s
    return unless text.include?('noun="phylactery"') || (text.include?('collapses to the') && text.include?('noun="lich"'))

    text.each_line do |line|
      id = line[RELIC_ID, 1]
      struck = id && line.include?('barrier appears around the object') # crimson, or crystal blue from a frostborne lich
      gone = id && (struck ? line.include?('then fades away entirely') : line.include?('begins to crack, then crumbles'))
      back = id && line.include?('shudders and moves seemingly of its own volition')
      fell = id && line.include?('grasps at the') && line.include?('and collapses to the')
      worn = line[RELIC_LICH, 1] if back || fell || (id && line.include?('steps forth')) # these lines name the lich that wears it
      bare = id ? nil : line[RELIC_FALLS, 1]
      next unless struck || gone || back || fell || worn || bare

      battle_lock.synchronize { relic_note(id, worn, bare, struck: struck, gone: gone, back: back, fell: fell) }
      events << [:battle]
    end
  end

  # What a line said of one, under the lock. worn: the lich that wears it; bare:
  # a lich that fell without a word of its phylactery.
  def self.relic_note(id, worn, bare, struck:, gone:, back:, fell:)
    @relics ||= {}
    pairs = (@relic_of ||= {})
    pairs[worn] = id if worn
    pairs.shift while pairs.size > RELIC_MOST
    if bare
      fell = true
      id = pairs[bare]
      unless id # nothing said which one it wore: it is the one that comes to the ground now (relic_late)
        falls = (@relic_falls ||= [])
        falls << { at: battle_now, room: relic_room }
        falls.shift while falls.size > RELIC_MOST
      end
    end
    return unless id && (struck || gone || back || fell)

    # The lich rises with it: the same one is whole when it falls again.
    @relics.delete(id) if back || fell
    return if back

    seen = @relics[id] ||= { blows: 0, room: relic_room, at: battle_now }
    seen[:fell] = battle_now if fell
    seen[:blows] += 1 if struck
    seen[:broke] ||= battle_now if gone
    @relics.shift while @relics.size > RELIC_MOST
  end

  def self.relic_room = (XMLData.room_count rescue nil)

  # Those in the room, and one just broken for a moment after.
  def self.relics_now
    here = ((GameObj.loot rescue nil) || []).select { |item| item.noun.to_s == 'phylactery' && item.name.to_s.end_with?(RELIC_NAME) }
                                            .to_h { |item| [item.id.to_s, item.name.to_s] }
    now = battle_now
    room = relic_room
    battle_lock.synchronize do
      seen = @relics ||= {}
      # Left behind in another room, its lich has risen by now, or someone broke it: what was counted is over.
      seen.delete_if { |_, one| one[:room] != room && now > (one[:fell] || one[:at] || now) + RELIC_RISES_MS }
      relic_late(seen, here.keys, now, room)
      just = seen.select { |_, one| one[:broke] && one[:room] == room && now < one[:broke] + RELIC_LAST_MS }.keys
      here.keys.reject { |id| seen.dig(id, :broke) }.union(just).map { |id| relic_entry(id, here[id] || RELIC_NAME, seen[id]) }
    end
  end

  # A fall that named no phylactery belongs to the one that came to the ground
  # with it: one nothing is known of yet, first seen about when the lich fell.
  def self.relic_late(seen, here, now, room)
    met = (@relic_met ||= {})
    met.keep_if { |id, _| here.include?(id) }
    here.each { |id| met[id] ||= now }
    falls = (@relic_falls ||= [])
    falls.reject! { |fall| fall[:room] != room || now > fall[:at] + RELIC_LATE_MS }
    falls.reject! do |fall|
      id = here.select { |one| seen[one].nil? && met[one] >= fall[:at] - RELIC_LATE_MS }.max_by { |one| met[one] }
      id && (seen[id] = { blows: 0, room: room, at: fall[:at], fell: fall[:at] })
    end
  end

  def self.relic_entry(id, name, seen)
    stage = seen.nil? ? 0 : (seen[:broke] ? 3 : seen[:blows].clamp(0, 2))
    art = [stage.zero? ? RELIC_ART : "#{RELIC_ART}_#{stage + 1}", RELIC_ART].find { |one| BattleArt.all.key?(one) }
    { id: id, name: name, full: name, noun: 'phylactery', art: art, **battle_size(RELIC_ART, nil), statuses: [RELIC_SAYS[stage]], badges: [], badge_lich: [], hp: nil,
      target: false, dead: false, relic: true, rises: relic_rises(seen) }
  end

  # Whole seconds until the lich rises; nil once broken, overdue, or when its fall was not seen.
  def self.relic_rises(seen)
    return if seen.nil? || seen[:broke] || seen[:fell].nil?

    left = ((seen[:fell] + RELIC_RISES_MS - battle_now) / 1000.0).ceil
    left if left.positive?
  end

  # Which picture a creature has, and how large it is drawn; looked up once a name.
  def self.battle_kind(id, name)
    unless BattleArt.all.equal?(@battle_kinds_art) # other pictures since
      @battle_kinds = nil
      @battle_kinds_art = BattleArt.all
    end
    (@battle_kinds ||= {})[name] ||= begin
      kind = creature_record(id)&.then { |rec| rec.respond_to?(:template) ? rec.template : nil }
      art = BattleArt.find(kind&.name, name)
      shape = art ? nil : UnknownArt.pick(name, kind.respond_to?(:type) ? kind.type : nil)
      { art: art, shape: shape, **battle_size(art, kind || battle_kind_of(art)) }.compact.freeze
    end
  end

  # The kind a picture is of, for a creature Lich knows no kind for (a ghostly one): it is drawn as large.
  def self.battle_kind_of(art)
    art && Lich::Gemstone::CreatureTemplate.all.find { |kind| BattleArt.slug(kind.name) == art }
  rescue StandardError
    nil
  end

  # These are drawn by another creature's height, mostly the one that brings them: whose, and how much of it.
  # The phylactery is a third of its lich; its picture has room for the barrier too.
  BATTLE_LIKE = { 'wooden_doll' => ['darkly inked fetish master', 0.5], 'treekin_sapling' => ['treekin druid', 0.75], RELIC_ART => ['lich', 0.44],
                  'kobold' => ['big ugly kobold', 0.9] }.freeze

  # By the most health a creature can have, whatever its name: a boss takes four places, a mega boss all the room there is.
  BATTLE_BOSS_HP = 5000
  BATTLE_MEGA_HP = 10_000
  BATTLE_MADE_UP_HP = 1_000_000 # people of the town have hundreds of millions, which says nothing of them

  # A boss is marked as one, and drawn full size. One that was raised to follow somebody is none.
  # A dead one has no health to go by: it stays what it was, so it lies where it fell, as large (battle_order forgets it).
  def self.battle_boss(cr)
    return cr if cr[:relic] || cr[:full].to_s.match?(/\Aanimated /i)
    ranks = (@battle_ranks ||= {})
    ranks[cr[:id]] = battle_rank(cr[:hp][1].to_i) if cr[:hp]
    ranks[cr[:id]] ? cr.merge(boss: ranks[cr[:id]], grow: 1.0) : cr
  end

  def self.battle_rank(most)
    return if most < BATTLE_BOSS_HP || most >= BATTLE_MADE_UP_HP

    most >= BATTLE_MEGA_HP ? :mega : :boss
  end

  def self.battle_template(name) = (Lich::Gemstone::CreatureTemplate[name] rescue nil)

  # @return [Hash] grow: how large it is drawn, like: what its height follows, if anything
  def self.battle_size(art, kind, max_hp = kind&.max_hp)
    name, share = BATTLE_LIKE[art.to_s.sub(/\A(#{RELIC_ART})_\d\z/o, '\1')]
    return { grow: battle_grow(kind.respond_to?(:height) ? kind.height : nil, max_hp) } unless name

    { grow: 1.0, like: { art: BattleArt.find(name), share: share, **battle_size(nil, battle_template(name)) }.freeze }
  end

  # Everyone keeps a place in the order they came; a new room starts over.
  def self.battle_order(list)
    room = (XMLData.room_count rescue nil)
    @battle_places = @battle_ranks = nil unless room == @battle_room
    @battle_room = room
    ids = list.map { |cr| cr[:id] }
    @battle_places = ((@battle_places || []) & ids) | ids
    @battle_ranks = (@battle_ranks || {}).slice(*ids)
    list.sort_by { |cr| @battle_places.index(cr[:id]) }
  end

  # The part's state while it shows (nil otherwise, so a hidden part costs nothing).
  # creatures and players: creatures_state and players_state, which CREATURES and PLAYERS show too.
  def self.battle_state(l6, creatures, players = nil)
    return nil unless part_read?(l6, 'battle')

    look = { names: settings['battle-names'] != false, health: BATTLE_HP_SHOWS.key?(settings['battle-health']) ? settings['battle-health'] : 'numbers',
             dead: battle_dead_show == 'off' ? false : battle_dead_show, test: battle_test?, art: CreatureArt.view }
    look.merge!(hazards: (creatures || {})[:hazards].to_a, hazard_test: hazard_test?) if settings['battle-hazards'] == true
    look[:bars] = battle_bars_size if settings['battle-bars'] == true
    look[:face] = BATTLE_FACES.key?(settings['battle-face']) ? settings['battle-face'] : 'right'
    look[:justify] = settings['battle-justify'] if %w[left right].include?(settings['battle-justify']) && settings['battle-formation'] != 'fixed'
    if battle_map?(l6)
      aim = BATTLE_MAP_CLICKS.key?(settings['battle-map-clicks']) ? settings['battle-map-clicks'] : 'creatures'
      look[:map] = { opacity: battle_map_opacity / 100.0, clicks: aim,
                     plates: settings['battle-map-plates'] != false, pan: aim == 'map' ? battle_map_moves : battle_map_pan } # (moved by the keys: drawn again)
    end
    look[:fixed] = BATTLE_FIXED.to_h { |what, _| [what.to_sym, battle_fixed_get(what)] }.merge(fit: settings['battle-fixed-fit'] != false) if settings['battle-formation'] == 'fixed'
    look[:bars_off] = BATTLE_BAR_SHOWS.filter_map { |what, (key, _)| what.to_sym if settings[key] == false }
    if BATTLE_DOLL_SIDES.key?(settings['battle-doll']) && settings['battle-doll'] != 'off'
      look[:doll] = { side: settings['battle-doll'], debuffs: settings['battle-doll-debuffs'] != false, buffs: settings['battle-doll-buffs'] != false,
                      bars: %w[doll compact].include?(settings['battle-bars-place']), compact: settings['battle-bars-place'] == 'compact',
                      hurt: settings['battle-doll-hurt-only'] != false, size: battle_doll_size }
      look[:doll][:fill] = true if settings['battle-doll-fill'] == true
      if look[:bars] && look[:doll][:compact] && !simple?
        look[:rt] = battle_rt unless settings[BATTLE_BAR_RT[0]] == false
        # The bonus chips are BATTLE's own here: each on or off apart from the BARS part's.
        look[:chips] = (exp_bonuses || []).reject { |key,| look[:bars_off].include?(key) }
      end
      unless simple?
        # Under its feet: your roundtime as a ring, and what you did last. Each has its room whether
        # or not there is anything to show in it, so nothing moves as they come and go.
        look[:doll][:ring] = settings['battle-doll-ring'] != false
        look[:doll][:status] = settings['battle-doll-status'] != false
        look[:doll][:times] = settings['battle-doll-times'] != false
        look[:ring] = battle_rt if look[:doll][:ring]
        look[:doll][:acts] = acts_lines
        look[:acts] = look[:test] ? acts_test : acts_now if acts_lines.positive?
      end
    end
    if loot_on?('battle-loot') && !simple?
      loot = look[:test] ? loot_test((look[:list] || []).dig(0, :id)) : loot_now
      look[:loot] = loot unless loot.empty?
    end
    if look[:doll] && battle_you_wanted?
      you = look[:test] ? battle_test_you : { hits: battle_you_hits_now, max: (Char.max_health.to_i rescue 0) }
      look[:you] = you unless you[:hits].empty?
    end
    # The pictures the other way round are made here, the first time they are wanted; the page follows as they come.
    if look[:face] == 'left' || look.dig(:doll, :side) == 'left'
      BattleArt.face_left
      look[:turned] = BattleArt.left_count
    end
    look[:people] = { group: settings['battle-group'] == true, room: settings['battle-room'] == true, hurt: settings['battle-group-hurt'] != false,
                      align: BATTLE_GROUP_ALIGNS.key?(settings['battle-group-align']) ? settings['battle-group-align'] : DEFAULT_SETTINGS['battle-group-align'] }
    look[:group] = look[:test] ? battle_test_group : battle_people(players, **look[:people]) if look[:people].values_at(:group, :room).any?
    look[:transfer] = true if look[:group] && look[:people][:hurt] && !look[:test] && battle_transfers? # (the test's people are made up)
    look[:group] += [battle_hider] if look[:group] && !look[:test] && battle_hider? # (whoever the row is for: it is nobody you can name)
    # Your group alone, and you have none: no row, and its room is the creatures'. (With the room's players too, their place is kept.)
    look.delete(:group) if look[:group] && look[:group].empty? && !look[:people][:room]
    return look.merge(battle_test_now) if look[:test]

    list = battle_order(((creatures || {})[:list] || []) + relics_now)
    list = list.reject { |cr| cr[:dead] } unless look[:dead]
    noun = (creatures || {})[:names] == 'noun'
    list = list.map { |cr| cr.merge(cr[:relic] ? {} : battle_kind(cr[:id], cr[:full]), name: noun && !cr[:noun].to_s.empty? ? cr[:noun] : cr[:name]).then { |one| battle_boss(one) } }
    list = look[:fixed] ? battle_slots(list, dead: battle_dead_stands?(look)) : list.tap { @battle_slots = nil }
    look.merge(list: list, hits: battle_hits_now)
  end

  # --- the pictures facing left -----------------------------------------------------------
  # The pictures are drawn facing right. Facing left (chosen, or with your doll at the left)
  # takes each one again the other way round, which BattleArt makes once, into a folder of
  # its own. Whoever chooses left is told first what that writes and how large it is.
  # @return [String, nil] "579 pictures, about 29.5 MB"; nil once they are made, or with no pictures
  def self.battle_left_owed
    count, bytes = BattleArt.left_owed
    return nil if count.zero?

    size = bytes < 1_048_576 ? 'under 1 MB' : "about #{format('%.1f', bytes / 1_048_576.0).sub(/\.0\z/, '')} MB"
    "#{count} #{count == 1 ? 'picture' : 'pictures'}, #{size}"
  end

  # The question a menu asks before left is chosen.
  def self.battle_left_ask
    owed = battle_left_owed
    owed && "The creature pictures face right. To face left, LODE draws each one again the other way round: #{owed}, " \
            "in data/lode/#{BattleArt::LEFT}. It does that once; the folder can be deleted while nothing faces left. Go ahead?"
  end

  # A left choice's name in SETTINGS, where nothing can ask: it says the same before it is chosen.
  def self.battle_left_label(text)
    owed = battle_left_owed
    owed ? "#{text} (first draws them facing left: #{owed})" : text
  end

  # Whether the room says somebody is hiding ("obvious signs of someone hiding"), as the filters last read it.
  def self.battle_hider?
    defined?(LodeFilters) && LodeFilters.respond_to?(:hidden_player_detected) && LodeFilters.hidden_player_detected == true
  end

  # What TRANSFER takes for a place (an injured foot is the leg's, to the game).
  BATTLE_TRANSFERS = %w[head neck rightEye leftEye chest abdomen back rightArm leftArm rightHand leftHand rightLeg leftLeg nsys].freeze
  BATTLE_TRANSFER_KEY = /\Agx_([A-Z][a-z]+)_([A-Za-z]+)\z/

  # Whether a click on a wound of one of your group takes it over: for an Empath, unless a click
  # on a wound is set to do something else (the doll's own choice: cure for an Empath, tend, or nothing).
  def self.battle_transfers?
    prof = (Stats.prof rescue nil).to_s
    prof == 'Empath' && doll_way(prof) == 'cure'
  end

  # The command for a click on one (key: gx_Name_area); nil for anybody not shown with that wound now.
  def self.battle_transfer_cmd(key, bt)
    name, area = key.to_s.match(BATTLE_TRANSFER_KEY)&.captures
    return nil unless name && BATTLE_TRANSFERS.include?(area) && bt && bt[:transfer]

    pc = (bt[:group] || []).find { |one| one[:name] == name && !one[:away] } or return nil
    return nil unless Array((pc[:hurt] || {})[area]).any? { |rank| rank.to_i.positive? }

    "transfer #{name} #{BODY[area][0]}"
  end

  # That one among the players along the top: nobody to name, no health to show.
  def self.battle_hider
    { name: 'Someone is hiding', status: nil, badge: status_icon('hidden'), lich: LichArt.player('hidden'), hp: nil, away: false, group: false, unseen: true }
  end

  # The roundtimes for the compact bars, as the ROUNDTIME part reads them: cast too unless that part has it off.
  def self.battle_rt
    rt = { hard: rt_gauge(:hard, XMLData.roundtime_end) }
    rt[:cast] = rt_gauge(:cast, XMLData.cast_roundtime_end) unless settings['rt-cast'].to_s == 'false'
    rt
  end

  # The fixed formation's places: each living creature keeps the one it took, the first
  # free one counted from you, until it dies or goes. (Another room has other creatures.)
  # dead: the dead stand where they fell, so they keep theirs until they are gone.
  # A boss takes four, two by two; a mega boss none: it has a side of its own.
  def self.battle_slots(list, dead: false, rows: battle_fixed_get('rows'))
    living = list.reject { |cr| (cr[:dead] && !dead) || cr[:boss] == :mega }
    rows = battle_rows(rows, living)
    held = (@battle_slots || {}).slice(*living.map { |cr| cr[:id] })
    taken = {}
    now = {}
    take = lambda do |cr, slot|
      cells = battle_cells(cr, slot, rows)
      next false if cells.nil? || cells.any? { |cell| taken[cell] }

      cells.each { |cell| taken[cell] = true }
      now[cr[:id]] = slot
      true
    end
    # (one that turns out to be a boss keeps its place while the three beside it are free)
    come = living.reject { |cr| held.key?(cr[:id]) && take.(cr, held[cr[:id]]) }
    come.each { |cr| (0..).find { |slot| take.(cr, slot) } }
    @battle_slots = now
    list.map { |cr| now.key?(cr[:id]) ? cr.merge(slot: now[cr[:id]]) : cr }
  end

  # A boss is two rows high, so there are two while one is there.
  def self.battle_rows(rows, list) = !text_mode? && list.any? { |cr| cr[:boss] == :boss } ? [rows, 2].max : rows

  # The places a creature takes from this one on, in columns of so many rows; nil where a boss does not fit.
  def self.battle_cells(cr, slot, rows)
    return [slot] if cr[:boss] != :boss || text_mode?
    return [slot, slot + 1] if rows == 1 # (a part too low for two rows)

    (slot % rows) + 1 < rows ? [slot, slot + 1, slot + rows, slot + rows + 1] : nil
  end

  # 1.2.0 had a switch there: saved settings and exported files may still hold it.
  def self.battle_dead_read(v) = [true, false].include?(v) ? (v ? 'count' : 'off') : v

  # What the right-click menu sets: the switches, and those with a list of their own.
  BATTLE_PICKS = { 'battle-health' => BATTLE_HP_SHOWS, 'battle-face' => BATTLE_FACES, 'battle-dead' => BATTLE_DEADS, 'battle-formation' => BATTLE_FORMATIONS, 'battle-justify' => BATTLE_JUSTIFIES, 'battle-doll' => BATTLE_DOLL_SIDES, 'battle-bars-place' => BATTLE_BARS_PLACES,
                   'battle-group-align' => BATTLE_GROUP_ALIGNS, 'battle-map-clicks' => BATTLE_MAP_CLICKS, 'battle-doll-actions' => ACT_LINES }.freeze
  BATTLE_KEYS = (%w[battle-names battle-hazards battle-group battle-room battle-bars battle-doll-debuffs battle-doll-buffs battle-doll-hurt-only battle-doll-hits battle-doll-ring battle-doll-status battle-doll-times battle-doll-fill battle-fixed-fit battle-group-hurt battle-map battle-map-plates battle-loot battle-arrivals battle-hazard-lines battle-companion battle-flavor] +
                 BATTLE_PICKS.keys).freeze

  # What is done with the dead, whatever an earlier LODE saved there (a switch: yes counted them).
  def self.battle_dead_show
    was = settings['battle-dead']
    return 'off' if was == false

    BATTLE_DEADS.key?(was) ? was : 'count'
  end

  def self.battle_set(key, value)
    return unless BATTLE_KEYS.include?(key) || BATTLE_BAR_SHOWS.any? { |_, (own, _)| own == key } || key == BATTLE_BAR_RT[0]
    return if BATTLE_PICKS.key?(key) && !BATTLE_PICKS[key].key?(value)

    settings[key] = value
    save_settings
  end

  def self.battle_bars_size = (settings['battle-bars-size'] || 100).to_i.clamp(*BATTLE_BARS_SIZE)

  # Whether the map is drawn behind the creatures: on, and BATTLE a part of the
  # board itself (in a panel of your own nothing cuts the map off at its edge).
  def self.battle_map?(l6) = settings['battle-map'] == true && !simple? && ((l6 || {})[:rects] || {}).key?('battle')

  # How strong it is drawn, in percent.
  def self.battle_map_opacity = (settings['battle-map-opacity'] || DEFAULT_SETTINGS['battle-map-opacity']).to_i.clamp(*BATTLE_MAP_OPACITY)

  # The strip's and the menu's stronger and fainter, on whole steps.
  def self.battle_map_step(way)
    step = BATTLE_MAP_STEP
    now = battle_map_opacity
    settings['battle-map-opacity'] = (way.to_i.positive? ? ((now / step) + 1) * step : ((now - 1) / step) * step).clamp(*BATTLE_MAP_OPACITY)
    save_settings
  end

  # The strip's own buttons (the map's are LodeMap's).
  def self.battle_map_click(key)
    case key
    when 'bmap_off' then battle_set('battle-map', false)
    when 'bmap_less' then battle_map_step(-1)
    when 'bmap_more' then battle_map_step(1)
    when 'bmap_clicks' then battle_set('battle-map-clicks', settings['battle-map-clicks'] == 'map' ? 'creatures' : 'map')
    when 'bmap_menu' then LodeMap.click(key)
    end
  end

  # The right-click menu's larger and smaller, on whole steps.
  def self.battle_bars_step(way)
    step = BATTLE_BARS_STEP
    now = battle_bars_size
    settings['battle-bars-size'] = (way.positive? ? (now / step + 1) * step : ((now - 1) / step) * step).clamp(*BATTLE_BARS_SIZE)
    save_settings
  end

  # One of the fixed formation's numbers (BATTLE_FIXED): its size, its spacing, its rows.
  def self.battle_fixed_get(what)
    key, range, _, usual = BATTLE_FIXED.fetch(what.to_s)
    (settings[key] || usual).to_i.clamp(*range)
  end

  # The size its creatures were last drawn at: less than asked where the rows do not fit. nil: not drawn.
  def self.battle_fixed_drawn = @battle_fixed_drawn

  # The right-click menu's steps. A smaller size starts from the one that is seen.
  def self.battle_fixed_step(what, way)
    key, range, step, = BATTLE_FIXED[what.to_s]
    return unless key

    now = battle_fixed_get(what)
    now = [now, battle_fixed_drawn].min if what.to_s == 'size' && way.negative? && battle_fixed_drawn
    settings[key] = (way.positive? ? ((now / step) + 1) * step : ((now - 1) / step) * step).clamp(*range)
    save_settings
  end

  def self.battle_doll_size = (settings['battle-doll-size'] || 100).to_i.clamp(*BATTLE_DOLL_SIZE)

  # The size the doll was last drawn at, in percent: less than asked where the part has no room for it. nil: not drawn.
  def self.battle_doll_drawn = @battle_doll_drawn

  # The right-click menu's larger and smaller, on whole steps. Smaller starts
  # from the size that is seen, so every click shows.
  def self.battle_doll_step(way)
    step = BATTLE_DOLL_STEP
    now = battle_doll_size
    now = [now, battle_doll_drawn].min if way.negative? && battle_doll_drawn
    # From a doll that fills the part, a step is from the size that is seen, and it is a size of its own again.
    if settings['battle-doll-fill'] == true
      now = battle_doll_drawn || now
      settings['battle-doll-fill'] = false
    end
    settings['battle-doll-size'] = (way.positive? ? ((now / step) + 1) * step : ((now - 1) / step) * step).clamp(*BATTLE_DOLL_SIZE)
    save_settings
  end

  # --- its test -------------------------------------------------------------------
  # Every creature there is a picture of, a few at a time, with statuses and
  # damage, until it is switched off or all have been. Not saved, and nothing
  # goes to the game.
  BATTLE_TEST_STATUSES = [%w[stunned], %w[prone webbed], [], %w[flying], %w[rooted poisoned burning]].freeze

  def self.battle_test_arts = BattleArt.all.keys.grep_v(/\A#{RELIC_ART}_\d\z/).sort

  def self.battle_test_set(on)
    @battle_test = on ? battle_now : nil
    @battle_test_hits = nil
  end

  def self.battle_test?
    sets = [(battle_test_arts.size / BATTLE_TEST_SET.to_f).ceil, 1].max
    @battle_test && battle_now < @battle_test + (sets * BATTLE_TEST_SECONDS * 1000) ? true : false
  end

  def self.battle_test_now
    now = battle_now
    set = (now - @battle_test) / (BATTLE_TEST_SECONDS * 1000)
    arts = battle_test_arts.each_slice(BATTLE_TEST_SET).to_a[set] || [nil] * 3
    start = @battle_test + (set * BATTLE_TEST_SECONDS * 1000)
    list = arts.each_with_index.map do |art, i|
      name = art ? art.tr('_', ' ') : 'creature'
      kind = art && battle_template(name)
      max = kind&.max_hp.to_i.positive? ? kind.max_hp : 600
      hits = battle_test_hits(set, i, max, start)
      left = max - hits.sum { |hit| hit[:at] <= now ? hit[:amount] : 0 }
      words = BATTLE_TEST_STATUSES[i % BATTLE_TEST_STATUSES.size]
      dead = left <= 0
      { id: "t#{i}", name: name, full: name, art: art, shape: art ? nil : %w[beast person ghost][i % 3], **battle_size(art, kind, max), statuses: dead ? ['dead'] : words, badges: dead ? [] : creature_marks(words),
        badge_lich: dead ? [] : creature_liches(words), hp: [[left, 0].max, max], target: i.zero?, dead: dead, up: hits.select { |hit| hit[:at] - 600 <= now && hit[:at] + BATTLE_HIT_MS > now } }
    end
    { list: list.map { |cr| battle_boss(cr.except(:up)) }, hits: list.to_h { |cr| [cr[:id], cr[:up]] } }
  end

  # The test's hits on you: two in each set, a light one and a hard one.
  def self.battle_test_you
    now = battle_now
    set = (now - @battle_test) / (BATTLE_TEST_SECONDS * 1000)
    start = @battle_test + (set * BATTLE_TEST_SECONDS * 1000)
    hits = [[18, 1200], [64, 4200]].each_with_index.map { |(amount, ms), k| { id: BATTLE_YOU, n: k, amount: amount, at: start + ms, red: true } }
    { hits: hits.select { |hit| hit[:at] - 600 <= now && hit[:at] + BATTLE_YOU_MS > now }, max: 300 }
  end

  # The hits of one of its creatures: the same each time it is asked. The second is killed.
  def self.battle_test_hits(set, i, max, start)
    (@battle_test_hits ||= {})[[set, i]] ||= begin
      parts = i == 1 ? [0.2, 0.3, 0.5] : [0.04, 0.12, 0.25]
      parts.each_with_index.map { |part, k| { id: "t#{i}", n: k, amount: (max * part).ceil, at: start + 900 + (i * 450) + (k * 1900), red: true } }
    end
  end
end
