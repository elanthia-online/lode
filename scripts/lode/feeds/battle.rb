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
    shown = part_shown?(model && model[:l6], 'battle')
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

  # Which picture a creature has, and how large it is drawn; looked up once a name.
  def self.battle_kind(id, name)
    unless BattleArt.all.equal?(@battle_kinds_art) # other pictures since
      @battle_kinds = nil
      @battle_kinds_art = BattleArt.all
    end
    (@battle_kinds ||= {})[name] ||= begin
      kind = creature_record(id)&.then { |rec| rec.respond_to?(:template) ? rec.template : nil }
      { art: BattleArt.find(kind&.name, name), grow: battle_grow(kind.respond_to?(:height) ? kind.height : nil, kind&.max_hp) }.freeze
    end
  end

  # Everyone keeps a place in the order they came; a new room starts over.
  def self.battle_order(list)
    room = (XMLData.room_count rescue nil)
    @battle_places = [] unless @battle_places && room == @battle_room
    @battle_room = room
    ids = list.map { |cr| cr[:id] }
    @battle_places = (@battle_places & ids) | ids
    list.sort_by { |cr| @battle_places.index(cr[:id]) }
  end

  # The part's state while it shows (nil otherwise, so a hidden part costs nothing).
  # creatures and players: creatures_state and players_state, which CREATURES and PLAYERS show too.
  def self.battle_state(l6, creatures, players = nil)
    return nil unless part_read?(l6, 'battle')

    look = { names: settings['battle-names'] != false, health: BATTLE_HP_SHOWS.key?(settings['battle-health']) ? settings['battle-health'] : 'numbers',
             dead: settings['battle-dead'] != false, test: battle_test?, art: CreatureArt.view }
    look.merge!(hazards: (creatures || {})[:hazards].to_a, hazard_test: hazard_test?) if settings['battle-hazards'] == true
    look[:bars] = battle_bars_size if settings['battle-bars'] == true
    look[:bars_off] = BATTLE_BAR_SHOWS.filter_map { |what, (key, _)| what.to_sym if settings[key] == false }
    look[:people] = { group: settings['battle-group'] == true, room: settings['battle-room'] == true }
    look[:group] = look[:test] ? battle_test_group : battle_people(players, **look[:people]) if look[:people].value?(true)
    return look.merge(battle_test_now) if look[:test]

    list = battle_order((creatures || {})[:list] || [])
    list = list.reject { |cr| cr[:dead] } unless look[:dead]
    noun = (creatures || {})[:names] == 'noun'
    list = list.map { |cr| cr.merge(battle_kind(cr[:id], cr[:full]), name: noun && !cr[:noun].to_s.empty? ? cr[:noun] : cr[:name]) }
    look.merge(list: list, hits: battle_hits_now)
  end

  def self.battle_set(key, value)
    return unless %w[battle-names battle-dead battle-health battle-hazards battle-group battle-room battle-bars].include?(key) || BATTLE_BAR_SHOWS.any? { |_, (own, _)| own == key }

    settings[key] = value
    save_settings
  end

  def self.battle_bars_size = (settings['battle-bars-size'] || 100).to_i.clamp(*BATTLE_BARS_SIZE)

  # The right-click menu's larger and smaller, on whole steps.
  def self.battle_bars_step(way)
    step = BATTLE_BARS_STEP
    now = battle_bars_size
    settings['battle-bars-size'] = (way.positive? ? (now / step + 1) * step : ((now - 1) / step) * step).clamp(*BATTLE_BARS_SIZE)
    save_settings
  end

  # --- its test -------------------------------------------------------------------
  # Every creature there is a picture of, a few at a time, with statuses and
  # damage, until it is switched off or all have been. Not saved, and nothing
  # goes to the game.
  BATTLE_TEST_STATUSES = [%w[stunned], %w[prone webbed], [], %w[flying], %w[rooted poisoned burning]].freeze

  def self.battle_test_arts = BattleArt.all.keys.sort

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
      kind = art && (Lich::Gemstone::CreatureTemplate[name] rescue nil)
      max = kind&.max_hp.to_i.positive? ? kind.max_hp : 600
      hits = battle_test_hits(set, i, max, start)
      left = max - hits.sum { |hit| hit[:at] <= now ? hit[:amount] : 0 }
      words = BATTLE_TEST_STATUSES[i % BATTLE_TEST_STATUSES.size]
      dead = left <= 0
      { id: "t#{i}", name: name, full: name, art: art, grow: battle_grow(kind&.height, max), statuses: dead ? ['dead'] : words, badges: dead ? [] : creature_marks(words),
        badge_lich: dead ? [] : creature_liches(words), hp: [[left, 0].max, max], target: i.zero?, dead: dead, up: hits.select { |hit| hit[:at] - 600 <= now && hit[:at] + BATTLE_HIT_MS > now } }
    end
    { list: list.map { |cr| cr.except(:up) }, hits: list.to_h { |cr| [cr[:id], cr[:up]] } }
  end

  # The hits of one of its creatures: the same each time it is asked. The second is killed.
  def self.battle_test_hits(set, i, max, start)
    (@battle_test_hits ||= {})[[set, i]] ||= begin
      parts = i == 1 ? [0.2, 0.3, 0.5] : [0.04, 0.12, 0.25]
      parts.each_with_index.map { |part, k| { id: "t#{i}", n: k, amount: (max * part).ceil, at: start + 900 + (i * 450) + (k * 1900), red: true } }
    end
  end
end
