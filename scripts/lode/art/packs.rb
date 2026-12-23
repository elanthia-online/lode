# The optional picture packs, and which picture stands for what.

module Lode
  # --- which picture a status, effect or spell has, by name, and the lich dolls -----
  # (data/lode/lich/lich_doll_*.png)
  module LichArt
    DIR = 'lich'
    # eeffectsbar's effects by name.
    EFFECTS = {
      'Bleeding' => 'bleeding', 'Major Bleed' => 'major_bleed', 'Blinded' => 'blinded', 'Poisoned' => 'poisoned',
      'Diseased' => 'disease', 'Stunned' => 'stun', 'Webbed' => 'webbed', 'Bind' => 'bound', 'Calm' => 'calm',
      'Confused' => 'confusion', 'Confusion' => 'confusion', 'Curse' => 'curse', 'Dazed' => 'dazed',
      'Doom Sign' => 'doom_sign', 'Frenzy' => 'frenzy', 'Mindwipe' => 'mindwipe', 'Overexerted' => 'overexerted',
      'Rooted' => 'rooted', 'Silenced' => 'silence', 'Sleep' => 'sleep', 'Sounds' => 'sounds', 'Sympathy' => 'sympathy',
      'Vertigo' => 'vertigo', 'Disoriented' => 'vertigo', 'Hiding' => 'hidden', 'Hidden' => 'hidden', 'Slow' => 'slowed',
      'Frozen' => 'frozen', 'Terrified' => 'terror', 'Vulnerable' => 'vulnerable', "Nature's Decay" => 'nature_s_decay',
      'Weakened' => 'weakened', 'Burning' => 'burning', 'Disarmed' => 'disarmed', 'Paralyzed' => 'paralysis',
      'Dead' => 'player_death', 'Kneeling' => 'kneeling', 'Prone' => 'prone', 'Sitting' => 'sitting',
      'Celerity' => 'celerity', 'Song of Tonis' => 'song_of_tonis', 'Rapid Fire' => 'rapid_fire',
      'Sword Hymn' => 'sword_hymn', 'Frostling Ward' => 'frostling_ward', 'Wall of Force' => 'wall_of_force',
      'Spirit Strike' => 'spirit_strike', 'Ethereal Censer' => 'ethereal_censer', 'Luminous Flight (1)' => 'flight',
      'Luminous Flight (2)' => 'flight', 'Luminous Flight (3)' => 'flight', 'Minor Loot Boost' => 'loot_boost',
      'Major Loot Boost' => 'loot_boost', 'Next Bounty' => 'next_bounty', 'Next Group Bounty' => 'next_bounty',
      'Hypothermia' => 'hypothermia', 'Creeping Dread' => 'creeping_dread', 'Crushing Dread' => 'crushing_dread',
      'Interference' => 'interference', 'Mass Interference' => 'interference', 'Earthen Fury' => 'earthen_fury',
      'Recently Dispelled' => 'recently_dispelled', 'Dispelled' => 'recently_dispelled', 'Decay' => 'decay',
      'Corrupt Essence' => 'corrupt_essence', 'Expose Weakness' => 'expose_weakness', 'Immolation' => 'immolation',
      'Mystic Impedance' => 'mystic_impedance', 'Demoralized' => 'demoralized', 'Holding Song' => 'holding_song',
      'Off Balance' => 'off_balance', 'Off-Balance' => 'off_balance', 'Hardened' => 'hardened',
      'Tangleweed' => 'tangleweed', 'Mass Calm' => 'mass_calm', 'Amputated' => 'amputated', 'Flaming Aura' => 'flaming_aura'
    }.merge(['Armor Support', 'Armored Evasion', 'Armored Casting', 'Armored Fluidity', 'Armored Stealth',
             'Armor Reinforcement', 'Armor Blessing'].to_h { |n| [n, 'armor_support'] }).freeze
    # The same, by lower-case name, for names the game sends with a count or
    # time after them ("Hypothermia (3) 1 mins", "Demoralized (-1)").
    EFFECT_KEYS = EFFECTS.transform_keys(&:downcase).freeze
    # Active spells the effects list shows, by number.
    SPELLS = { 506 => 'celerity', 515 => 'rapid_fire', 1035 => 'song_of_tonis', 1212 => 'shroud_of_deception',
               140 => 'wall_of_force', 919 => 'wizard_s_shield', 240 => 'magic_shield' }
             .merge((9504..9510).to_h { |n| [n, 'armor_support'] }).freeze
    # ecreature's status words, first match wins.
    CREATURE = [
      [/\Astun/, 'stun'], [/\A(?:unconscious|sleep)/, 'sleep'], [/\Aweb/, 'webbed'], [/\A(?:frozen|immobil)/, 'frozen'],
      [/\A(?:held|bind|bound|entangle)/, 'bound'], [/\Aroot/, 'rooted'], [/\Acalm/, 'calm'], [/\A(?:prone|grounded)/, 'prone'],
      [/\Asitting/, 'sitting'], [/\Akneel/, 'kneeling'], [/\A(?:flying|hovering|airborne)/, 'flight'], [/\Asounds/, 'sounds'],
      [/\Anatures_decay/, 'nature_s_decay'], [/\A(?:weakened|crippled)/, 'weakened'], [/\Asilenced/, 'silence'],
      [/\Ahidden/, 'hidden'], [/\Ablind/, 'blinded'], [/\Aburning/, 'burning'], [/\Adisarmed/, 'disarmed'],
      [/\Aamputated/, 'amputated'], [/\Atangleweed/, 'tangleweed'], [/\A(?:recently_)?dispelled/, 'recently_dispelled'],
      [/\Ademoraliz/, 'demoralized'], [/\Aoff[_ -]balance/, 'off_balance'], [/\Ahardened/, 'hardened'],
      [/\Ahypothermi/, 'hypothermia'], [/\Amass_calm/, 'mass_calm'], [/\Aexpose_weakness/, 'expose_weakness'],
      [/\Amystic_impedance/, 'mystic_impedance'], [/\Acorrupt_essence/, 'corrupt_essence'],
      [/\Aslow/, 'slowed'], [/\Aterrified/, 'terror'], [/\Apanic/, 'panic'], [/\Apoison/, 'poisoned'],
      [/\Aparalyz/, 'paralysis'], [/\A(?:vulnerable|sunburst)/, 'vulnerable'], [/\Adisoriented/, 'vertigo'],
      [/\A(?:dazed|hypnotism)/, 'dazed'], [/\Alimb_favored/, 'limb_favored'], [/\A(?:roundtime|breeze)/, 'roundtime'],
      [/\Ashielded/, 'magic_shield'], [/\Asympath/, 'sympathy'], [/\Ariding/, 'riding']
    ].freeze
    # A player's status, first match wins (as STATUS_ICONS).
    PLAYER = [
      [/dead/i, 'player_death'], [/stun/i, 'stun'], [/sleep|unconscious/i, 'sleep'], [/web/i, 'webbed'],
      [/frozen/i, 'frozen'], [/held|bound|bind/i, 'bound'], [/root/i, 'rooted'], [/calm/i, 'calm'],
      [/prone|lying/i, 'prone'], [/sitting/i, 'sitting'], [/kneel/i, 'kneeling'], [/sympathy/i, 'sympathy'],
      [/hidden|hiding/i, 'hidden'], [/fly/i, 'flight']
    ].freeze
    # For an icon with no item of its own (a dead creature, the counters): only specs that mean one thing.
    SPECS = {
      'skull.dead' => 'dead_creature', 'bolt.stun' => 'stun', 'zzz.sleep' => 'sleep', 'web.web' => 'webbed',
      'flake.frozen' => 'frozen', 'chain.held' => 'bound', 'roots.prone' => 'rooted', 'moon.calm' => 'calm',
      'down.prone' => 'prone', 'down.posture' => 'prone', 'chair.posture' => 'sitting', 'kneel.posture' => 'kneeling',
      'hearts.empath' => 'sympathy', 'unseen.hidden' => 'hidden', 'wing.spell' => 'flight', 'wing.buff' => 'flight',
      'watch.cooldown' => 'roundtime', 'compass.cooldown' => 'next_bounty', 'coin.cooldown' => 'loot_boost',
      'shield.armor' => 'armor_support'
    }.freeze

    def self.effect(name)
      EFFECTS[name.to_s] || EFFECT_KEYS[name.to_s.strip.sub(/\s*\(.*\z/, '').downcase]
    end

    def self.creature(word) = CREATURE.find { |rx, _| word.to_s =~ rx }&.last
    def self.player(status) = PLAYER.find { |rx, _| status.to_s =~ rx }&.last
    def self.for_spec(spec) = SPECS[spec.to_s]

    # True when the dolls are in dir (data/lode).
    def self.installed?(dir)
      %w[lich_doll_robed.png lich_doll_outline.png].all? { |f| File.file?(File.join(dir, DIR, f)) }
    end
  end

  # The professions with a picture, by name; nil for anyone whose is not known.
  module ProfArt
    SLUGS = %w[bard cleric empath monk paladin ranger rogue sorcerer warrior wizard].freeze

    def self.slug(prof)
      s = prof.to_s.downcase
      SLUGS.include?(s) ? s : nil
    end
  end

  # --- the status pictures (data/lode/bw1) -------------------------
  # The statuses, effects, professions, counters and roundtimes as white ink
  # on nothing, so a tint colors them. Optional: each is in Line::STATUS as
  # line art too, which stands in for whatever is missing. A changed set goes
  # in a folder with the next number, so no open page keeps an old picture.
  module BwArt
    DIR = 'bw1'
    SPECS = { 'claw.creature' => 'creature', 'hazard.hazard' => 'hazard', 'alien.alien' => 'empyrean', 'saucer.saucer' => 'skyship',
              'portal.onslaught' => 'onslaught', 'person.unknown' => 'unknown_player' }.freeze
    # Effects that go by another's name in LichArt but have a picture of their own.
    EFFECTS = { 'Next Group Bounty' => 'next_group_bounty' }.freeze

    # The set's names on disk, for art[:bw].
    def self.found(dir) = Dir[File.join(dir, DIR, '*.png')].to_h { |p| [File.basename(p, '.png'), true] }
    def self.installed?(dir) = File.file?(File.join(dir, DIR, 'stun.png'))

    # The same pictures colored in, as icon art and as line art, for art[:full].
    FULL_DIRS = { icons: 'full1', line: 'full1line' }.freeze
    def self.found_full(dir) = FULL_DIRS.values.flat_map { |d| Dir[File.join(dir, d, '*.png')].map { |p| ["#{d}/#{File.basename(p)}", true] } }.to_h

    # The colored in picture's file while a window draws in full color, nil when there is none.
    def self.full(src, name)
      return unless Lode.full?

      file = "#{FULL_DIRS[Lode.line_mode? ? :line : :icons]}/#{name}.png"
      file if src[:full]&.key?(file)
    end

    # The picture's name; Other debuff or Other buff for what has none.
    def self.pick(spec, slug: nil, prof: nil, name: nil)
      [EFFECTS[name], ("prof_#{prof}" if prof), slug, LichArt.for_spec(spec), SPECS[spec]].find { |n| n && Line::STATUS.key?(n) } ||
        (spec.to_s.end_with?('.debuff') ? 'other_debuff' : 'other_buff')
    end

    # Its file, as the window drawing now shows it: the art, or line art.
    def self.file(src, name) = !Lode.line_mode? && src[:bw]&.key?(name) ? "#{DIR}/#{name}.png" : Line.file_name("bw_#{name}")
  end

  # --- the hotbars' pictures (data/lode/hotbar1) -------------------
  # One for every spell, maneuver, stance and basic button, white on nothing
  # as Line's are, so the same tint colors them. Optional: a button without
  # one shows its drawn picture. A changed set goes in a folder with the
  # next number, so no open page keeps an old picture.
  module HotArt
    DIR = 'hotbar1'
    SAME = { 'c_sbash' => 's_bash' }.freeze # one move in two lists

    # The set's names on disk, for art[:hot].
    def self.found(dir) = Dir[File.join(dir, DIR, '*.png')].to_h { |p| [File.basename(p, '.png'), true] }

    # A drawn picture's name ("s901", "c_feint", "heal", "kill") as the set has it.
    def self.name_of(drawn)
      @spells ||= HOT_SPELL_DRAWN.to_h { |num, spec| [spec.split('.').first, num.to_s] }
      name = drawn.to_s
      SAME[name] || @spells[name] || name
    end

    def self.file(drawn) = "#{DIR}/#{name_of(drawn)}.png"

    # The same pictures colored in, as icon art and as line art, for art[:hot_full].
    FULL_DIRS = { icons: 'hotfull1', line: 'hotfull1line' }.freeze
    def self.found_full(dir) = FULL_DIRS.values.flat_map { |d| Dir[File.join(dir, d, '*.png')].map { |p| ["#{d}/#{File.basename(p)}", true] } }.to_h

    # The colored in picture's file, nil when there is none.
    def self.full(src, drawn, line)
      file = "#{FULL_DIRS[line ? :line : :icons]}/#{name_of(drawn)}.png"
      file if src[:hot_full]&.key?(file)
    end
  end

  # One badge per drawn icon, except that statuses with no drawn icon of
  # their own (the catch-all dot) but a picture of their own (tangleweed,
  # demoralized...) get a badge each. Every icon style shows the same count.
  def self.badge_key(word)
    spec = CREATURE_STATUS_ICONS.find { |rx, _| word =~ rx }&.last || 'dot.debuff'
    spec == 'dot.debuff' ? [spec, LichArt.creature(word)] : [spec]
  end

  # The pictures for a creature's badges, in creature_marks' order.
  def self.creature_liches(words)
    words.map { |w| [badge_key(w), LichArt.creature(w)] }.uniq(&:first).map(&:last)
  end

  # A creature's badges, one per distinct badge.
  def self.creature_marks(words)
    words.map { |w| [badge_key(w), CREATURE_STATUS_ICONS.find { |rx, _| w =~ rx }&.last || 'dot.debuff'] }.uniq(&:first).map(&:last)
  end
end
