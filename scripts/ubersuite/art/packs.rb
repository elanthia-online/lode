# The optional picture packs, and which picture stands for what.

module UberSuiteWebUI
  # --- the lich pixel art, the third icon style ------------------------------------
  # data/ubersuite_webui/lich/: lg_<name>.png, an illustration of a lich (64
  # px, for large icons), and sm_<name>.png, a symbol (32 px, medium and
  # small). Anything without lich art keeps its drawn icon.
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
      [/\Ashielded/, 'magic_shield'], [/\Asympath/, 'sympathy']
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

    def self.file(slug, large) = "#{DIR}/#{large ? 'lg' : 'sm'}_#{slug}.png"

    def self.effect(name)
      EFFECTS[name.to_s] || EFFECT_KEYS[name.to_s.strip.sub(/\s*\(.*\z/, '').downcase]
    end

    def self.creature(word) = CREATURE.find { |rx, _| word.to_s =~ rx }&.last
    def self.player(status) = PLAYER.find { |rx, _| status.to_s =~ rx }&.last
    def self.for_spec(spec) = SPECS[spec.to_s]

    # True when the art is in dir (data/ubersuite_webui).
    def self.installed?(dir)
      %w[lich_doll_robed.png lich_doll_outline.png sm_stun.png lg_stun.png].all? { |f| File.file?(File.join(dir, DIR, f)) }
    end
  end

  # --- the neon icons, the usual icon art -----------------------------------------
  # data/ubersuite_webui/neon/<size>/<name>.png: the 77 statuses, by the lich
  # set's names (LichArt maps an effect, status or spec to one), each drawn
  # at SIZES. Anything without one keeps its drawn icon.
  module NeonArt
    DIR = 'neon'
    SIZES = [16, 24, 36, 48, 72, 128].freeze
    # Its own, for the creatures heading (the lich set has none of these).
    SPECS = { 'claw.creature' => 'creature', 'hazard.hazard' => 'hazard', 'alien.alien' => 'empyrean',
              'saucer.saucer' => 'skyship', 'portal.onslaught' => 'onslaught' }.freeze

    def self.for_spec(spec) = SPECS[spec.to_s]

    # The smallest file at least twice the size it is drawn, so it stays
    # sharp on a high-DPI screen.
    def self.file(slug, px) = "#{DIR}/#{SIZES.find { |s| s >= px.to_f * 2 } || SIZES.last}/#{slug}.png"

    # True when the art is in dir (data/ubersuite_webui).
    def self.installed?(dir) = SIZES.all? { |s| File.file?(File.join(dir, DIR, s.to_s, 'stun.png')) }
  end

  # --- the roundtime gates (data/ubersuite_webui/gates) ---------------------
  # The Roundtime part's icons: a barred, chained stone gate for roundtime
  # and a gilded arch with a blue portal for cast roundtime, at the neon
  # set's sizes and 256. Optional: without them the badges are drawn.
  module GateArt
    DIR = 'gates'
    SIZES = [16, 24, 36, 48, 72, 128, 256].freeze

    def self.file(kind, px) = "#{DIR}/#{SIZES.find { |s| s >= px.to_f * 2 } || SIZES.last}/#{kind}_rt_gate.png"

    def self.installed?(dir) = SIZES.all? { |s| %w[hard cast].all? { |k| File.file?(File.join(dir, DIR, s.to_s, "#{k}_rt_gate.png")) } }
  end

  # --- the painterly creature art (data/ubersuite_webui/paint) ---------------
  # One tile per creature family, cut from the user's painterly concept
  # sheets at the neon set's six sizes. The set is scanned once at first
  # use: dropping new fam_<slug>.png files in (every size) is enough.
  module PaintArt
    DIR = 'paint'
    SIZES = [16, 24, 36, 48, 72, 128].freeze

    def self.file(slug, px) = "#{DIR}/#{SIZES.find { |s| s >= px.to_f * 2 } || SIZES.last}/fam_#{slug}.png"

    def self.installed?(dir) = File.file?(File.join(dir, DIR, '48', 'fam_troll.png'))

    # The slugs with a tile on disk (the 48s stand for every size).
    def self.slugs(dir)
      Dir[File.join(dir, DIR, '48', 'fam_*.png')].to_h { |p| [File.basename(p, '.png').sub('fam_', ''), true] }
    end
  end

  # --- the profession portraits (data/ubersuite_webui/prof) ------------------
  # One painted portrait for each of the ten professions, at the neon set's
  # six sizes, for the rows in PLAYERS.
  module ProfArt
    DIR = 'prof'
    SIZES = [16, 24, 36, 48, 72, 128].freeze
    SLUGS = %w[bard cleric empath monk paladin ranger rogue sorcerer warrior wizard].freeze

    def self.file(slug, px) = "#{DIR}/#{SIZES.find { |s| s >= px.to_f * 2 } || SIZES.last}/prof_#{slug}.png"

    # The tile for a profession's name, nil for anyone whose is not known.
    def self.slug(prof)
      s = prof.to_s.downcase
      SLUGS.include?(s) ? s : nil
    end

    def self.installed?(dir) = File.file?(File.join(dir, DIR, '48', 'prof_wizard.png'))
  end

  # Which painterly tile a creature gets: special names first, then name
  # rules inside the catch-all families, then the family itself (with
  # aliases), then its body type. nil keeps the claw marks.
  module CreatureArt
    NAMES = { 'brackish bilge mass' => 'ooze', 'cinereous chthonian sybil' => 'harpy', 'enormous mosquito' => 'insect',
              'ki-lin' => 'unicorn', 'maw spore' => 'fungus', 'roiling crimson angargeist' => 'ghost',
              'shining winged disir' => 'disir', 'spectral black warhorse' => 'equine', 'treekin sapling' => 'tree' }.freeze
    FAMILY_RULES = {
      'humanoid' => [[/skelet|\bbony\b/, 'skeleton'], [/\blich\b/, 'lich'], [/mummy/, 'mummy'],
                     [/vampire|strigoi|incubus/, 'vampire'], [/arachne/, 'arachne'], [/cyclops/, 'cyclops'],
                     [/bandit/, 'reiver'], [/wendigo/, 'yeti'],
                     [/rotting|decaying|putrefied|corpse|ghast|festering|drowned|desiccated|\btaint\b/, 'zombie']],
      'elemental' => [[/fire|lava|phoenix|blazing|\bash\b/, 'elemental_fire'],
                      [/\bice\b|cold|glaci|slush|frost/, 'elemental_ice'], [/water|wyrd|steam/, 'elemental_water'],
                      [/lightning|crackling|fulminating/, 'elemental_lightning'], [/\bair\b|skayl|wind/, 'elemental_air']],
      'reptilian' => [[/snake|viper|cobra|rattlesnake|sidewinder|moccasin|serpent/, 'snake'],
                      [/wyrm|drake|dragon/, 'dragon']],
      'arachnid' => [[/scorpion|whiptail/, 'scorpion']],
      'giant' => [[/skelet/, 'skeleton']], 'troll' => [[/skelet/, 'skeleton']]
    }.freeze
    FAMILY = { 'reptilian' => 'lizard', 'elemental' => 'elemental_earth', 'goliath' => 'empyrean', 'globoid' => 'ooze',
               'grahnk' => 'ogre', 'dweller' => 'troll', 'grimswarm' => 'orc', 'aivren' => 'bird', 'shrub' => 'bush',
               'creeper' => 'bush', 'tumbleweed' => 'bush', "vor'taz" => 'vortaz', "n'ecare" => 'necare' }.freeze
    TYPES = { 'biped' => 'humanoid', 'quadruped' => 'paw', 'avian' => 'bird', 'insect' => 'insect',
              'arachnid' => 'arachnid', 'ophidian' => 'snake', 'worm' => 'worm', 'globoid' => 'ooze',
              'plantlife' => 'plant', 'elemental' => 'elemental_earth', 'hybrid' => 'chimeric',
              'crustacean' => 'crab' }.freeze

    def self.slug(name, family, type)
      n = name.to_s.downcase.tr('_', ' ')
      hit = NAMES[n]
      return hit if hit

      fam = family.to_s.downcase
      unless fam.empty?
        rule = (FAMILY_RULES[fam] || []).find { |re, _| n =~ re }
        return rule[1] if rule

        return FAMILY[fam] || fam.tr(" '", '_')
      end
      TYPES[type.to_s.downcase]
    end
  end

  # --- the e-panels' original emoji, for the emoji button ---------------------
  # Copied from eplayer, ecreature and eeffectsbar so that, with the button
  # on, each thing shows what its own e-panel shows.

  PROF_EMOJI = {
    'Bard' => U8[0x1F3B5], 'Cleric' => U8[0x1F64F], 'Empath' => U8[0x2764, 0xFE0F, 0x200D, 0x1FA79], 'Monk' => U8[0x1F44A],
    'Paladin' => U8[0x1F6E1, 0xFE0F], 'Ranger' => U8[0x1F3F9], 'Rogue' => U8[0x1F5E1, 0xFE0F], 'Sorcerer' => U8[0x1F52E],
    'Warrior' => U8[0x2694, 0xFE0F], 'Wizard' => U8[0x1FA84]
  }.freeze
  # eplayer's status emoji, first match wins.
  PLAYER_STATUS_EMOJI = [
    [/dead/i, U8[0x1FAA6]], [/stun/i, U8[0x26A1]], [/sleep|unconscious/i, U8[0x1F4A4]], [/web/i, U8[0x1F578, 0xFE0F]],
    [/frozen/i, U8[0x2744, 0xFE0F]], [/held|bound|bind/i, U8[0x26D3, 0xFE0F]], [/root/i, U8[0x1FAB5]], [/calm/i, U8[0x1F60C]],
    [/prone|lying/i, U8[0x1F6CC]], [/sitting/i, U8[0x1FA91]], [/kneel/i, U8[0x1F9CE]], [/sympathy/i, U8[0x1F47A]],
    [/hidden|hiding/i, U8[0x1F977]], [/fly/i, U8[0x1FABD]]
  ].freeze
  # ecreature's status emoji, by its status words.
  CREATURE_STATUS_EMOJI = [
    [/\Acalm/, U8[0x1F60C]], [/\A(?:frozen|immobil)/, U8[0x2744, 0xFE0F]], [/\A(?:held|bind|bound|entangle)/, U8[0x26D3, 0xFE0F]],
    [/\Aroot/, U8[0x1FAB5]], [/\A(?:unconscious|sleep)/, U8[0x1F4A4]], [/\Aweb/, U8[0x1F578, 0xFE0F]], [/\Astun/, U8[0x26A1]],
    [/\A(?:prone|grounded)/, U8[0x2B07, 0xFE0F]], [/\A(?:flying|hovering|airborne)/, U8[0x1FABD]], [/\Asitting/, U8[0x1FA91]],
    [/\Akneel/, U8[0x1F9CE]], [/\Asounds/, U8[0x1F442]], [/\Anatures_decay/, U8[0x1F940]], [/\A(?:weakened|crippled)/, U8[0x1FAE0]],
    [/\Asilenced/, U8[0x1F507]], [/\Ablind/, U8[0x1F60E]], [/\Aburning/, U8[0x1F525]], [/\A(?:disarmed|amputated)/, U8[0x1FAF3]],
    [/\Aslow/, U8[0x1F40C]], [/\Aterrified/, U8[0x1F631]], [/\Apoison/, U8[0x1F922]], [/\Aparalyz/, U8[0x1F5FF]],
    [/\A(?:vulnerable|sunburst)/, U8[0x1F4A5]], [/\Adisoriented/, U8[0x1F635, 0x200D, 0x1F4AB]], [/\Alimb_favored/, U8[0x1FA79]],
    [/\Apanic/, U8[0x203C, 0xFE0F]], [/\A(?:dazed|hypnotism)/, U8[0x1F300]], [/\A(?:roundtime|breeze)/, U8[0x231B]],
    [/\Ahidden/, U8[0x1F977]], [/\Ashielded/, U8[0x1F6E1, 0xFE0F]], [/\Asympath/, U8[0x1F60D]]
  ].freeze
  # eeffectsbar's emoji by effect name.
  EFFECT_EMOJI = {
    'Bleeding' => U8[0x1FA78], 'Major Bleed' => U8[0x1FA78, 0x1FA78], 'Blinded' => U8[0x1F60E], 'Poisoned' => U8[0x1F922],
    'Diseased' => U8[0x1F92E], 'Stunned' => U8[0x26A1], 'Webbed' => U8[0x1F578, 0xFE0F], 'Bind' => U8[0x26D3, 0xFE0F],
    'Calm' => U8[0x1F60C], 'Confused' => U8[0x2753], 'Confusion' => U8[0x2753], 'Curse' => U8[0x1F608], 'Dazed' => U8[0x1F300],
    'Doom Sign' => U8[0x2620, 0xFE0F], 'Frenzy' => U8[0x1F621], 'Mindwipe' => U8[0x1F92F], 'Overexerted' => U8[0x1F975],
    'Rooted' => U8[0x1FAB5], 'Silenced' => U8[0x1F507], 'Sleep' => U8[0x1F4A4], 'Sounds' => U8[0x1F442],
    'Sympathy' => U8[0x1F60D], 'Vertigo' => U8[0x1F635, 0x200D, 0x1F4AB], 'Hiding' => U8[0x1F977], 'Slow' => U8[0x1F40C],
    'Frozen' => U8[0x2744, 0xFE0F], 'Terrified' => U8[0x1F631], 'Vulnerable' => U8[0x1F4A5], "Nature's Decay" => U8[0x1F940],
    'Weakened' => U8[0x1FAE0], 'Burning' => U8[0x1F525], 'Disarmed' => U8[0x1FAF3], 'Paralyzed' => U8[0x1F5FF],
    'Disoriented' => U8[0x1F635, 0x200D, 0x1F4AB],
    'Dead' => U8[0x1FAA6], 'Kneeling' => U8[0x1F9CE], 'Prone' => U8[0x1F6CC], 'Sitting' => U8[0x1FA91], 'Hidden' => U8[0x1F977],
    'Celerity' => U8[0x23F1, 0xFE0F], 'Song of Tonis' => U8[0x1F3B5], 'Rapid Fire' => U8[0x23E9, 0xFE0F],
    'Sword Hymn' => U8[0x1F3B9], 'Frostling Ward' => U8[0x1F9E5], 'Wall of Force' => U8[0x1F9F1], 'Spirit Strike' => U8[0x2728],
    'Ethereal Censer' => U8[0x26B1, 0xFE0F], 'Luminous Flight (1)' => U8[0x1FABD], 'Luminous Flight (2)' => U8[0x1FABD],
    'Luminous Flight (3)' => U8[0x1FABD], 'Minor Loot Boost' => U8[0x1F4B8], 'Major Loot Boost' => U8[0x1F4B8],
    'Next Bounty' => U8[0x1F9ED], 'Next Group Bounty' => U8[0x1F9ED]
  }.merge(['Armor Support', 'Armored Evasion', 'Armored Casting', 'Armored Fluidity', 'Armored Stealth',
           'Armor Reinforcement', 'Armor Blessing'].to_h { |n| [n, U8[0x1F6E1, 0xFE0F]] }).freeze
  SPELL_EMOJI = { 506 => U8[0x23F1, 0xFE0F], 515 => U8[0x23E9, 0xFE0F], 1035 => U8[0x1F3B5], 1212 => U8[0x1F978],
                  140 => U8[0x1F9F1], 919 => U8[0x1F9D9, 0x200D, 0x2642, 0xFE0F], 240 => U8[0x26AA] }.freeze
  # For icons that have no item of their own: counters, hazards, treasure.
  SPEC_EMOJI = {
    'claw.creature' => U8[0x1F400], 'hazard.hazard' => U8[0x26A0, 0xFE0F], 'skull.dead' => U8[0x1F480],
    'alien.alien' => U8[0x1F47D], 'saucer.saucer' => U8[0x1F6F8], 'portal.onslaught' => U8[0x1F6A8],
    'person.unknown' => U8[0x1F464],
    'gem.gem' => U8[0x1F48E], 'chest.treasure' => U8[0x1F4E6], 'sack.treasure' => U8[0x1F45C],
    'coin.treasure' => U8[0x1FA99], 'book.codex' => U8[0x1F4DA]
  }.merge(%w[swords.warrior dagger.rogue wand.wizard cross.cleric mend.empath orb.sorcerer bow.ranger note.bard lotus.monk
             crest.paladin].zip(%w[Warrior Rogue Wizard Cleric Empath Sorcerer Ranger Bard Monk Paladin])
                          .to_h { |spec, prof| [spec, PROF_EMOJI[prof]] }).freeze

  GLYPH_EMOJI = { "bolt" => U8[0x26A1], "zzz" => U8[0x1F4A4], "web" => U8[0x1F578, 0xFE0F], "flake" => U8[0x2744, 0xFE0F],
                  "chain" => U8[0x26D3, 0xFE0F], "moon" => U8[0x1F60C], "down" => U8[0x1F6CC], "chair" => U8[0x1FA91],
                  "kneel" => U8[0x1F9CE], "unseen" => U8[0x1F977], "wing" => U8[0x1FABD], "roots" => U8[0x1FAB5],
                  "hearts" => U8[0x1F47A], "lens" => U8[0x1F50D], "sparkle" => U8[0x2728] }.freeze

  def self.spec_emoji(spec)
    return unless spec

    SPEC_EMOJI[spec] || GLYPH_EMOJI[spec.to_s.split(".").first] || U8[0x2022]
  end

  # One badge per drawn icon, except that statuses with no drawn icon of
  # their own (the catch-all dot) but lich art of their own (tangleweed,
  # demoralized...) get a badge each. Every icon style shows the same count.
  def self.badge_key(word)
    spec = CREATURE_STATUS_ICONS.find { |rx, _| word =~ rx }&.last || 'dot.debuff'
    spec == 'dot.debuff' ? [spec, LichArt.creature(word)] : [spec]
  end

  # The lich art for a creature's badges, in creature_marks' order.
  def self.creature_liches(words)
    words.map { |w| [badge_key(w), LichArt.creature(w)] }.uniq(&:first).map(&:last)
  end

  # A creature's badges and their emoji, pairwise, one per distinct badge.
  def self.creature_marks(words)
    pairs = words.map do |w|
      [badge_key(w), CREATURE_STATUS_ICONS.find { |rx, _| w =~ rx }&.last || "dot.debuff",
       CREATURE_STATUS_EMOJI.find { |rx, _| w =~ rx }&.last || U8[0x2022]]
    end
    pairs.uniq(&:first).map { |_, spec, emoji| [spec, emoji] }
  end
end
