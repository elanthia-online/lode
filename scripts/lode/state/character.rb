# Wounds, hands, room, creatures and players.

module Lode
  # --- the suite's game state ---------------------------------------------------
  # Read from Lich itself, and from the e-panels (their running state, or the
  # settings they saved) so there is one source of truth for each thing.

  PROF_ICONS = {
    'Warrior' => 'swords.warrior', 'Rogue' => 'dagger.rogue', 'Wizard' => 'wand.wizard', 'Cleric' => 'cross.cleric',
    'Empath' => 'mend.empath', 'Sorcerer' => 'orb.sorcerer', 'Ranger' => 'bow.ranger', 'Bard' => 'note.bard',
    'Monk' => 'lotus.monk', 'Paladin' => 'crest.paladin'
  }.freeze

  # Status words, as GameObj reports them => icon. First match wins.
  STATUS_ICONS = [
    [/dead/i, 'skull.dead'], [/stun/i, 'bolt.stun'], [/sleep|unconscious/i, 'zzz.sleep'], [/web/i, 'web.web'],
    [/frozen/i, 'flake.frozen'], [/held|bound|bind/i, 'chain.held'], [/root/i, 'roots.prone'], [/calm/i, 'moon.calm'],
    [/prone|lying/i, 'down.prone'], [/sitting/i, 'chair.posture'], [/kneel/i, 'kneel.posture'],
    [/sympathy/i, 'hearts.empath'], [/hidden|hiding/i, 'unseen.hidden'], [/fly/i, 'wing.spell']
  ].freeze

  # The effects eeffectsbar_sagapanel tracks, each with its own icon.
  DEBUFF_GLYPHS = {
    'Bleeding' => 'drop', 'Major Bleed' => 'drops', 'Blinded' => 'unseen', 'Poisoned' => 'vial', 'Diseased' => 'plague',
    'Stunned' => 'bolt', 'Webbed' => 'web', 'Bind' => 'chain', 'Calm' => 'moon', 'Confused' => 'question',
    'Confusion' => 'question', 'Curse' => 'hex', 'Dazed' => 'spiral', 'Doom Sign' => 'skull', 'Frenzy' => 'flame',
    'Mindwipe' => 'burst', 'Overexerted' => 'sweat', 'Rooted' => 'roots', 'Silenced' => 'mute', 'Sleep' => 'zzz',
    'Sounds' => 'sound', 'Sympathy' => 'hearts', 'Vertigo' => 'spiral', 'Hiding' => 'unseen', 'Slow' => 'snail',
    'Frozen' => 'flake', 'Terrified' => 'bang', 'Vulnerable' => 'burst', "Nature's Decay" => 'leaf',
    'Weakened' => 'wane', 'Burning' => 'flame', 'Disarmed' => 'disarm', 'Paralyzed' => 'lock', 'Disoriented' => 'spiral'
  }.freeze
  ARMOR_NAMES = ['Armor Support', 'Armored Evasion', 'Armored Casting', 'Armored Fluidity', 'Armored Stealth',
                 'Armor Reinforcement', 'Armor Blessing'].freeze
  BUFF_ICONS = {
    'Celerity' => 'watch.buff', 'Song of Tonis' => 'note.buff', 'Rapid Fire' => 'haste.buff', 'Sword Hymn' => 'note.buff',
    'Frostling Ward' => 'flake.buff', 'Wall of Force' => 'wall.buff', 'Spirit Strike' => 'sparkle.buff',
    'Ethereal Censer' => 'urn.buff', 'Luminous Flight (1)' => 'wing.buff', 'Luminous Flight (2)' => 'wing.buff',
    'Luminous Flight (3)' => 'wing.buff', 'Minor Loot Boost' => 'coin.cooldown', 'Major Loot Boost' => 'coin.cooldown'
  }.merge(ARMOR_NAMES.to_h { |n| [n, 'shield.armor'] }).freeze
  SPELL_ICONS = {
    506 => 'watch.spell', 515 => 'haste.spell', 1035 => 'note.spell', 1212 => 'sparkle.spell', 140 => 'wall.spell',
    919 => 'wand.spell', 240 => 'shield.spell'
  }.merge((9504..9510).to_h { |n| [n, 'shield.armor'] }).freeze
  COOLDOWN_ICONS = { 'Next Bounty' => 'compass.cooldown', 'Next Group Bounty' => 'compass.cooldown' }.freeze
  WALL_OF_THORNS = /\AWall of Thorns Poison \d+\z/.freeze

  HAZARD_RX = /\b(acidic cloud of mist|glimmering boltstone apparatus|pale hovering runestone|cloud|unearthly silvery blue globe|spiraling ghostly rift|sandstorm|vine|black metal bomb|black void|windy vortex|web|whirlwind|frigid cyclone|swirling sanguine orb|eerie crimson mist|fiery tempest|chaotic spatial anomaly)\b/i.freeze
  # A hazard's picture (pictures/status), by its name, the first that matches.
  # One whose picture is not made yet has the next that matches; none, the warning sign.
  HAZARD_ART = [
    [/acidic|acid mist/, 'hazard_acid_mist'], [/crimson mist/, 'hazard_crimson_mist'],
    # A fire cloud begins as an ominous cloud; Call Lightning (125) is a churning, then a dark cloud: the lightning bolt.
    [/(?:fire|ominous) cloud|cloud of (?:fire|flame)/, 'hazard_fire_cloud'], [/green cloud/, 'hazard_acid_mist'],
    [/gas cloud|cloud of gas/, 'hazard_gas_cloud'], [/cloud/, 'hazard_cloud'], [/\bweb\b/, 'hazard_web'],
    [/\bvine\b/, 'hazard_vine'], [/sandstorm/, 'hazard_sandstorm'], [/cyclone/, 'hazard_cyclone'], [/vortex|whirlwind/, 'hazard_vortex'],
    [/tempest/, 'hazard_tempest'], [/\bvoid\b/, 'hazard_void'], [/\brift\b/, 'hazard_rift'], [/anomaly/, 'hazard_anomaly'],
    [/\bglobe\b/, 'hazard_globe'], [/\borb\b/, 'hazard_orb'], [/runestone/, 'hazard_runestone'], [/apparatus/, 'hazard_apparatus'],
    [/\bbomb\b/, 'hazard_bomb']
  ].freeze
  DIR_NAMES = { 'north' => 'n', 'northeast' => 'ne', 'east' => 'e', 'southeast' => 'se', 'south' => 's',
                'southwest' => 'sw', 'west' => 'w', 'northwest' => 'nw', 'up' => 'up', 'down' => 'down',
                'out' => 'out' }.freeze
  MOVE_RX = /\A(?:n|ne|e|se|s|sw|w|nw|u|d|north|northeast|east|southeast|south|southwest|west|northwest|up|down|out)\z/i.freeze

  # A creature's status words (ecreature_sagapanel's vocabulary) => icon.
  CREATURE_STATUS_ICONS = [
    [/\Astun/, 'bolt.stun'], [/\A(?:unconscious|sleep)/, 'zzz.sleep'], [/\Aweb/, 'web.web'],
    [/\A(?:frozen|immobil)/, 'flake.frozen'], [/\A(?:held|bind|bound|entangle)/, 'chain.held'], [/\Aroot/, 'roots.prone'],
    [/\Acalm/, 'moon.calm'], [/\A(?:prone|grounded)/, 'down.prone'], [/\Asitting/, 'chair.posture'],
    [/\Akneel/, 'kneel.posture'], [/\A(?:flying|hovering|airborne)/, 'wing.spell'], [/\Asounds/, 'sound.debuff'],
    [/\Anatures_decay/, 'leaf.debuff'], [/\A(?:weakened|crippled)/, 'wane.debuff'], [/\Asilenced/, 'mute.debuff'],
    [/\Ahidden/, 'unseen.hidden'], [/\Ablind/, 'unseen.debuff'], [/\Aburning/, 'flame.debuff'],
    [/\A(?:disarmed|amputated)/, 'disarm.debuff'], [/\Aslow/, 'snail.debuff'], [/\A(?:terrified|panic)/, 'bang.debuff'],
    [/\Apoison/, 'vial.debuff'], [/\Aparalyz/, 'lock.debuff'], [/\A(?:vulnerable|sunburst)/, 'burst.debuff'],
    [/\A(?:disoriented|dazed|hypnotism)/, 'spiral.debuff'], [/\Alimb_favored/, 'drop.debuff'],
    [/\A(?:roundtime|breeze)/, 'watch.cooldown'], [/\Ashielded/, 'shield.spell'], [/\Asympath/, 'hearts.empath'],
    [/\Ariding/, 'paw.prone']
  ].freeze
  # Lich's crtrStatus names, in ecreature's words.
  CRTR_NAMES = { 'immobilized' => 'frozen', 'sleeping' => 'unconscious', 'calm' => 'calmed' }.freeze
  # The one status the room text can name.
  TEXT_STATUS = [
    [/calmed|calm/i, 'calmed'], [/frozen|immobilized|terrified/i, 'frozen'], [/held/i, 'held'], [/rooted/i, 'rooted'],
    [/unconscious|slumber|sleeping/i, 'unconscious'], [/webbed|webbing/i, 'webbed'], [/stunned/i, 'stunned'],
    [/prone|lying down|knocked to the ground/i, 'prone'], [/flying/i, 'flying'], [/sitting/i, 'sitting'],
    [/sounds/i, 'sounds'], [/kneeling/i, 'kneeling']
  ].freeze

  def self.status_icon(status) = STATUS_ICONS.find { |rx, _| status.to_s =~ rx }&.last

  # A YAML file read only, parsed again only when it changes.
  def self.yaml_file(path)
    return {} unless File.exist?(path)

    @yaml_cache ||= {}
    mtime = File.mtime(path)
    cached = @yaml_cache[path]
    return cached[1] if cached && cached[0] == mtime

    require 'yaml'
    data = YAML.safe_load(File.read(path), permitted_classes: [Hash, Array, String, Integer, Float, TrueClass,
                                                               FalseClass, NilClass, Symbol], aliases: false)
    data = {} unless data.is_a?(Hash)
    @yaml_cache[path] = [mtime, data]
    data
  rescue StandardError
    {}
  end

  def self.lichwindows(section)
    data = yaml_file(File.join(DATA_DIR, @early ? @early[:game] : XMLData.game.to_s, who_name, 'lichwindows.yaml'))
    data[section].is_a?(Hash) ? data[section] : {}
  end

  def self.safely(name, fallback)
    yield
  rescue StandardError => e
    debug "#{name}: #{e.message}"
    fallback
  end

  def self.hands_state
    item = lambda do |obj|
      n = obj&.name.to_s
      n.empty? || n == 'Empty' ? nil : n
    end
    prep = XMLData.prepared_spell.to_s
    prep = nil if prep.empty? || prep == 'None'
    reserve = GameObj.reserve
    rows = [['RIGHT', item.(GameObj.right_hand), nil], ['LEFT', item.(GameObj.left_hand), nil], ['PREP', prep, nil]]
    3.times do |i|
      rows << ["R#{i + 1}", reserve && item.(reserve[i]), reserve ? nil : "R#{i + 1}, a reserve slot: the game has not sent it yet"]
    end
    rows
  end

  def self.room_state
    room = (Room.current rescue nil)
    extra = nil
    if room && room.wayto.is_a?(Hash)
      cmds = room.wayto.values.select { |v| v.is_a?(String) && v.strip !~ MOVE_RX }.map(&:strip).uniq
      extra = cmds.first(3).join(', ') unless cmds.empty?
    end
    uid = XMLData.room_id
    { lich: room&.id&.to_s, uid: uid.to_i.positive? ? uid.to_s : nil, title: XMLData.room_title.to_s.delete('[]').strip,
      exits: (XMLData.room_exits || []).map { |e| DIR_NAMES[e.to_s.downcase] || e.to_s.downcase }, extra: extra }
  end

  # ecreature_sagapanel's logic, built into this script, once start_creatures has run.
  def self.creature_window
    @own_creatures && defined?(LodeCreatures) ? LodeCreatures : nil
  end

  CREATURE_HOOK = 'lode_creatures'.freeze
  # The turn-ins the bounty button starts, by ecreature's command for them.
  BOUNTY_WORKFLOWS = { 'bounty:herb' => 'run_herb_bounty_workflow', 'bounty:gem' => 'run_gem_bounty_workflow',
                       'bounty:guild' => 'run_guild_bounty_workflow', 'bounty:guard' => 'run_guard_bounty_workflow',
                       'bounty:furrier' => 'run_furrier_bounty_workflow', 'bounty:skin' => 'run_skin_bounty_workflow' }.freeze

  # Starts the built-in creature logic: ecreature's saved settings (the
  # onslaught timer follows --onslaught), the bounty as it stands, and a
  # hook for panic, Empyrean captains and the recent lines it reads.
  def self.start_creatures
    return unless defined?(LodeCreatures)

    cw = LodeCreatures
    cw.load_settings!
    cw.onslaught_timer_enabled = settings['onslaught'] != false
    cw.ensure_runtime_state!
    cw.reset_bounty_origin_context!(Room.current&.id)
    cw.capture_bounty_origin_context
    cw.parse_bounty_from_checkbounty
    @creature_clock = { signature: cw.bounty_state_signature, bounty: Time.now, onslaught: Time.at(0), workflow: nil }
    DownstreamHook.remove(CREATURE_HOOK) rescue nil
    DownstreamHook.add(CREATURE_HOOK, proc do |line|
      begin
        if @own_creatures
          cw.push_recent_line(line.to_s.strip)
          cw.track_panic_line(line.to_s)
          cw.onslaught_heard(line.to_s.gsub(/<[^>]*>/, '').strip) if line.to_s.match?(cw::ONSLAUGHT_WORDS)
          if line.to_s.match?(/captain|(?:captai|capta|capt|cap|ca|c)</i)
            plain = line.to_s.gsub(/<[^>]*>/, '')
            cw.reset_empyrean_since_captain_count! if plain =~ cw::CAPTAIN_FLEE_PATTERN || plain =~ cw::CAPTAIN_DEFEATED_PATTERN
          end
        end
      rescue StandardError => e
        debug "creature hook: #{e.message}"
      end
      line
    end, persist: false)
    @own_creatures = true
  rescue StandardError => e
    msg "Creature tracking could not start: #{e.message}"
  end

  # ecreature's main loop, for the built-in copy: kill counts every pass,
  # the bounty every second and "gem onslaught" when it is due (see
  # LodeCreatures.onslaught_ask_due?), but neither
  # while a turn-in runs (it owns the bounty and the connection) or go2 walks.
  def self.creatures_tick
    return unless @own_creatures

    cw = LodeCreatures
    clock = @creature_clock
    dead = cw.dead_creatures_now
    targets = GameObj.targets || []
    cw.assign_sequence_numbers!(targets + dead)
    cw.update_target_kills(targets, dead)
    cw.reset_kill_metrics_if_inactive(dead)
    cw.track_owned_room_kills(dead)
    cw.track_empyrean_kills(dead)
    if clock[:workflow] && !clock[:workflow].alive?
      clock[:workflow] = nil
      clock[:signature] = cw.bounty_state_signature # the turn-in's result is the new baseline
    end
    return if clock[:workflow]

    if Time.now - clock[:bounty] > cw::BOUNTY_POLL_SECONDS
      before = clock[:signature]
      cw.parse_bounty_from_checkbounty
      now = cw.bounty_state_signature
      cw.reset_bounty_origin_context!(Room.current&.id) if now != before && now.first != before&.first
      clock[:signature] = now
      cw.capture_bounty_origin_context if cw.bounty_origin_npc_id.nil?
      clock[:bounty] = Time.now
    end
    # With its calendar hidden, one known to be on is still asked about until
    # it ends: the Empyrean kill counts start again then.
    return unless cw.onslaught_timer_enabled && (cal_on?('onslaught') || cw.onslaught_active?) &&
                  !Script.running?('go2') && !LodeCharManager.open?
    return unless cw.onslaught_ask_due?(Time.now, clock[:onslaught])

    clock[:onslaught] = Time.now if quiet_job { cw.refresh_onslaught! }
  rescue StandardError => e
    debug "creatures tick: #{e.message}"
  ensure
    onslaught_seen if @own_creatures
  end

  # The bounty button: the turn-in runs here on a thread of its own, one at a time.
  def self.bounty_action(cmd)
    return msg('Creature tracking is not running.') unless @own_creatures

    work = BOUNTY_WORKFLOWS[cmd]
    return msg("No turn-in for #{cmd}.") unless work
    return msg('A bounty turn-in is already running; wait for it to finish.') if @creature_clock[:workflow]&.alive?

    @creature_clock[:workflow] = Thread.new do
      LodeCreatures.public_send(work)
    rescue StandardError => e
      msg "Bounty turn-in failed: #{e.class} - #{e.message}"
    end
  end

  # The shared WHO PROFESSION roster (*lode roster fills it): lowercased name => profession.
  def self.profession_map
    yaml_file(File.join(DATA_DIR, XMLData.game.to_s, 'playerwindow_professions.yaml'))
  end

  def self.group_nouns
    return [] unless Group.respond_to?(:checked?) && Group.checked?

    Group.members.map { |g| g.noun.to_s }
  rescue StandardError
    []
  end

  def self.players_state
    profs = profession_map
    group = group_nouns
    list = (GameObj.pcs || []).reject { |pc| pc.noun.to_s == Char.name.to_s }.map do |pc|
      prof = profs[pc.noun.to_s.downcase]
      status = pc.status.to_s
      badge = status_icon(status)
      member = group.include?(pc.noun.to_s)
      tip = [pc.name.to_s, prof || 'profession not known (*lode roster <profession>)',
             (status.empty? ? nil : status), (member ? 'in your group' : nil)].compact.join(' - ')
      { name: pc.noun.to_s, icon: PROF_ICONS[prof] || 'person.unknown', prof: ProfArt.slug(prof),
        badges: badge ? [badge] : [], group: member,
        badge_lich: [LichArt.player(status)], status: status.empty? ? nil : status,
        tip: clip(tip, 200) }
    end
    list = list.each_with_index.sort_by { |pc, i| [pc[:group] ? 0 : 1, i] }.map(&:first)
    { count: list.size, list: list }
  end
end
