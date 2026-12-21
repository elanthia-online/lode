# Bounty lines, creature records and effects.

module UberSuiteWebUI
  def self.bounty_lines(cw)
    lines = []
    action = nil
    if cw
      head, detail = cw.onslaught_texts
      lines << ["#{head}#{" - #{detail}" if detail}", :gold, 'portal.onslaught'] if head
      task = cw.bounty_task_line.to_s
      status = cw.bounty_status_line.to_s
      text = [task, status].reject(&:empty?).join(' - ')
      lines << [text, cw.bounty_complete? ? :gold : nil] unless text.empty?
      act = cw.bounty_action_line
      cmd = cw.bounty_action_cmd
      if act
        busy = act.start_with?('In progress')
        action = [act, busy ? 'The turn-in is running' : 'Runs the bounty turn-in for this step',
                  !busy && cmd.to_s =~ /\A\*cw\w+\z/ ? true : false]
      end
    else
      task = XMLData.bounty_task.to_s.strip
      lines << [task.empty? ? 'No bounty' : task.split(/(?<=\.)\s+/).first, nil]
      lines << ['Creature tracking is starting...', :dim]
    end
    [lines.first(2), action]
  end

  def self.creature_record(id)
    return unless defined?(Lich::Gemstone::Creature)

    Lich::Gemstone::Creature[id]
  rescue StandardError
    nil
  end

  # The painterly tile for a creature name, or nil to keep the claw marks:
  # the bestiary looked up once per name, kept only while its tile is on disk.
  def self.paint_slugs
    @paint_slugs ||= PaintArt.slugs(File.join(DATA_DIR, 'ubersuite_webui'))
  end

  def self.creature_fam(name)
    a = art
    return unless a && a[:paint] && defined?(Lich::Gemstone::CreatureTemplate)

    @fam_cache = {} if !@fam_cache || @fam_cache.size > 4000
    key = name.to_s
    return @fam_cache[key] if @fam_cache.key?(key)

    t = safely('creature fam', nil) { Lich::Gemstone::CreatureTemplate[key] }
    slug = CreatureArt.slug(t ? t.name.to_s : key, t&.family, t&.type)
    @fam_cache[key] = slug && paint_slugs[slug] ? slug : nil
  end

  # Every status in effect on a creature. ecreature_sagapanel's list when it
  # runs (Lich's crtrStatus statuses plus what it reads from the text);
  # otherwise Lich's statuses plus the one the room text names.
  def self.creature_statuses(obj, cw)
    if cw.respond_to?(:creature_status_fix)
      begin
        return cw.creature_status_fix(obj.status, obj.name, obj.id).to_s.split.uniq
      rescue StandardError => e
        debug "ecreature statuses: #{e.message}"
      end
    end
    words = Array(creature_record(obj.id)&.statuses).map { |w| CRTR_NAMES[w.to_s] || w.to_s }
    text = TEXT_STATUS.find { |rx, _| obj.status.to_s =~ rx }&.last
    (words + [text]).compact.reject(&:empty?).uniq
  end

  def self.creature_hp(id)
    rec = creature_record(id)
    return unless rec.respond_to?(:health) && rec.health && rec.max_health.to_i.positive?

    [rec.health.to_i, rec.max_health.to_i]
  end

  def self.creatures_state
    cw = creature_window
    npcs = GameObj.npcs || []
    targets = GameObj.targets || []
    target_id = XMLData.current_target_id.to_s
    dead = npcs.select { |n| n.status.to_s =~ /dead/i }
    hazards = cw ? Array(cw.current_hazards) : (GameObj.loot || []).select { |o| o.name.to_s !~ /disk/i && o.name.to_s =~ HAZARD_RX }
    counts = [['claw.creature', targets.size, 'Creatures you can target'],
              ['hazard.hazard', hazards.size, clip(hazards.empty? ? 'No hazards' : "Hazards: #{hazards.map(&:name).join(', ')}", 200)],
              ['skull.dead', dead.size, 'Dead creatures (click one to loot it)']]
    if cw
      aliens = cw.instance_variable_get(:@cw_empyrean_kill_count).to_i
      ships = cw.instance_variable_get(:@cw_empyrean_since_captain_kill_count).to_i
      counts << ['alien.alien', aliens, 'Empyrean kills'] if aliens.positive?
      counts << ['saucer.saucer', ships, 'Skyship kills since the last captain'] if ships.positive?
    end
    list = targets.map do |t|
      words = creature_statuses(t, cw)
      marks = creature_marks(words)
      { id: t.id.to_s, name: t.name.to_s, full: t.name.to_s, noun: t.noun.to_s, icon: 'claw.creature',
        fam: creature_fam(t.name), statuses: words,
        badges: marks.map(&:first), badge_emojis: marks.map(&:last), badge_lich: creature_liches(words),
        hp: creature_hp(t.id), target: t.id.to_s == target_id, dead: false }
    end
    list += dead.map do |t|
      { id: t.id.to_s, name: t.name.to_s, full: t.name.to_s, noun: t.noun.to_s, icon: 'skull.dead', statuses: ['dead'],
        badges: [], hp: nil, target: false,
        dead: true }
    end
    lines, action = bounty_lines(cw)
    { counts: counts, list: list.select { |c| c[:id] =~ /\A\d+\z/ }, lines: lines, action: action,
      hazards: hazards.map { |h| h.name.to_s },
      names: settings['creature-names'] == 'noun' ? 'noun' : 'full', target_row: settings['target-row'] != false }
  end

  # Rounded up, so 2h 59m shows as 3h.
  def self.effect_time(seconds)
    s = seconds.to_i
    return "#{(s / 3600.0).ceil}h" if s >= 3600
    return "#{(s / 60.0).ceil}m" if s >= 60

    "#{[s, 0].max}s"
  end

  def self.long_time(seconds)
    h, rest = seconds.to_i.divmod(3600)
    m, s = rest.divmod(60)
    return "#{h}h #{m}m" if h.positive?

    m.positive? ? "#{m}m #{s}s" : "#{s}s"
  end

  # Your effects, minus the ones turned off in eeffectsbar_sagapanel's saved
  # settings. Timed ones get a ring that empties from the longest time we have seen.
  def self.effects_state
    disabled = Array(lichwindows('effectsbar')['disabled_effects']).map { |n| n.to_s.strip.downcase }
    tracked = lambda do |name|
      key = name.to_s.strip.downcase
      !disabled.include?(key) && !(name.to_s =~ WALL_OF_THORNS && disabled.include?('wall of thorns poison'))
    end
    now = Time.now.to_f
    @fx_peak ||= {}
    @fx_end ||= {}
    clock = fx_clock?
    seen = {}
    out = []
    add = lambda do |name, spec, expires, emoji = nil, lich = nil|
      key = name.to_s.downcase
      return if seen[key] || !tracked.(name)

      left = expires && expires.to_f - now
      return if left && left <= 0

      seen[key] = true
      if left
        peak = @fx_peak[key] = [@fx_peak[key].to_f, left].max
        ring = (left / peak * Icons::RING_STEPS).ceil.clamp(1, Icons::RING_STEPS)
      end
      emoji ||= EFFECT_EMOJI[name.to_s] || (name.to_s =~ WALL_OF_THORNS ? U8[0x1F922] : nil)
      lich ||= LichArt.effect(name) || (name.to_s =~ WALL_OF_THORNS ? 'poisoned' : nil)
      if left && clock
        # The same every time it is read (an end that wanders by under 2 s
        # is the same end), so the page is not redrawn as it counts down;
        # the browser turns the ring and counts the time.
        end_ms = (expires.to_f * 1000).round
        held = @fx_end[key]
        held = nil if held && (held[:end_ms] - end_ms).abs >= 2000
        cl = @fx_end[key] = held || { start_ms: end_ms - (peak * 1000).round, end_ms: end_ms }
        out << { name: name.to_s, icon: spec, color: spec.split('.', 2).last.to_sym, emoji: emoji, lich: lich, time: ' ',
                 clock: cl, tip: clip("#{name}: ends at #{Time.at(cl[:end_ms] / 1000.0).strftime('%-I:%M:%S %p')}", 120) }
        return
      end
      out << { name: name.to_s, icon: spec, color: spec.split('.', 2).last.to_sym, ring: ring, emoji: emoji, lich: lich,
               time: left ? effect_time(left) : '', tip: clip(left ? "#{name}: #{long_time(left)} left" : name.to_s, 120) }
    end
    add.('Dead', 'skull.dead', nil) if checkdead
    add.('Kneeling', 'kneel.posture', nil) if checkkneeling
    add.('Prone', 'down.posture', nil) if checkprone
    add.('Sitting', 'chair.posture', nil) if checksitting
    add.('Hidden', 'unseen.hidden', nil) if checkhidden
    Effects::Debuffs.to_h.each do |name, expires|
      next unless name.is_a?(String)

      glyph = DEBUFF_GLYPHS[name] || (name =~ WALL_OF_THORNS ? 'vial' : 'bang')
      add.(name, "#{glyph}.debuff", expires)
    end
    Effects::Buffs.to_h.each { |name, expires| add.(name, BUFF_ICONS[name], expires) if name.is_a?(String) && BUFF_ICONS[name] }
    SPELL_ICONS.each do |num, spec|
      spell = Spell[num]
      next unless spell&.active?

      add.(spell.name, spec, Time.now + spell.timeleft.to_f * 60, SPELL_EMOJI[num], LichArt::SPELLS[num])
    end
    Effects::Cooldowns.to_h.each { |name, expires| add.(name, COOLDOWN_ICONS[name], expires) if name.is_a?(String) && COOLDOWN_ICONS[name] }
    @fx_peak.select! { |k, _| seen[k] }
    @fx_end.select! { |k, _| seen[k] }
    out
  end
end
