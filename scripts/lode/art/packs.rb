# The pictures LODE comes with, and which one stands for what.

module Lode
  # --- the pictures (scripts/lode/pictures) ---------------------------------
  # hotbar, status and feed, bars for the bars' frames and fills, and the lich
  # dolls: all in full color, and all palette PNGs, 256 colors at most, so they
  # stay small and the grayscale ones are made here by changing the palette.
  module Pictures
    DIR = File.expand_path('../pictures', __dir__)
    GRAY = 'gray1' # in data/lode; the next number after a change to gray_png
    # A folder's grayscale: where in data/lode, and what makes it.
    GRAYS = { 'hotbar' => [GRAY, :gray_png], 'status' => ['gray_status1', :white_png], 'bars' => ['gray_bars1', :plain_gray_png],
              'hazards' => ['gray_hazards1', :gray_png], 'unknown' => ['gray_unknown1', :plain_gray_png] }.freeze
    GRAY_LIST = 'made.txt'

    # Forgotten when LODE is loaded again: an update can bring other pictures.
    @names = {}
    @unmade = {}

    # The names of a folder's pictures, looked up once.
    def self.names(kind) = @names[kind] ||= Dir.glob(File.join(DIR, kind, '*.png')).to_h { |p| [File.basename(p, '.png'), true] }
    def self.have?(kind, name) = names(kind).key?(name.to_s)

    # Whether it has its grayscale one. WebUI refuses a page that names a missing
    # picture, so one that could not be made shows in color.
    def self.gray?(kind, name) = !@unmade[[kind, name.to_s]]

    # Where a picture is for a page: the full color one LODE comes with, or the grayscale one made of it.
    def self.url(src, kind, name, gray: false) = gray && gray?(kind, name) ? "#{src[:prefix]}#{GRAYS.fetch(kind).first}/#{name}.png" : "#{src[:pics]}#{kind}/#{name}.png"

    # Every grayscale picture, in data/lode: made on the first start, and
    # again when a picture changes (made.txt holds each one's check).
    # @return [Integer] how many were made
    def self.ensure_gray(dir)
      # Each counts as not made until it is, so whatever goes wrong, no page names a missing one.
      GRAYS.each_key { |kind| names(kind).each_key { |name| @unmade[[kind, name]] = true } }
      GRAYS.sum { |kind, (folder, how)| make_grays(kind, File.join(dir, folder), how) }
    end

    # What made.txt lists. One that cannot be read counts as empty: every picture is then made again.
    def self.made_list(list)
      File.file?(list) ? File.binread(list).lines.map(&:split).select { |pair| pair.size == 2 }.to_h : {}
    rescue SystemCallError
      {}
    end

    # One that cannot be read, made or written is left out, whatever its error, and tried again at the next start.
    # from, every: where they are and their names, for pictures LODE does not come with (CustomArt).
    def self.make_grays(kind, place, how, from = File.join(DIR, kind), every = names(kind).keys)
      list = File.join(place, GRAY_LIST)
      made = made_list(list)
      sums = {}
      fresh = every.count do |name|
        bytes = File.binread(File.join(from, "#{name}.png"))
        sum = Zlib.crc32(bytes).to_s(16)
        target = File.join(place, "#{name}.png")
        known = made[name] == sum && File.file?(target)
        unless known
          gray = public_send(how, bytes) or next
          FileUtils.mkdir_p(place)
          Art.place(target, gray)
        end
        sums[name] = sum
        @unmade.delete([kind, name])
        !known
      rescue StandardError
        false
      end
      begin
        Art.place(list, sums.map { |name, sum| "#{name} #{sum}\n" }.join) if fresh.positive?
      rescue SystemCallError
        nil # they are made again at the next start
      end
      fresh
    end

    # A palette PNG with only its palette changed. Yields its colors, how solid
    # each is and on how many pixels; takes a gray for each and, when that changes too, how solid.
    # Each pixel has to be one plain byte: 8 bits, a palette, no interlace, no row filters.
    # @return [String, nil] nil for a picture that is not so
    def self.repaint(png)
      parts = chunks(png)
      width, height, depth, type, _, _, lace = parts.assoc('IHDR')[1].unpack('NNC5')
      return nil unless [depth, type, lace] == [8, 3, 0]

      colors = parts.assoc('PLTE')[1].bytes.each_slice(3).to_a
      alphas = parts.assoc('tRNS')&.last.to_s.bytes
      alphas.fill(255, alphas.size...colors.size)
      count = Array.new(colors.size, 0)
      rows = Zlib::Inflate.inflate(parts.select { |type, _| type == 'IDAT' }.map(&:last).join)
      return nil unless rows.bytesize == height * (width + 1) && (0...height).all? { |y| rows.getbyte(y * (width + 1)).zero? }

      height.times { |y| rows.byteslice(y * (width + 1) + 1, width).each_byte { |i| count[i] += 1 } }
      grays, clear = yield colors, alphas, count
      new = { 'PLTE' => grays.flat_map { |v| [v] * 3 }.pack('C*') }
      new['tRNS'] = clear.pack('C*') if clear
      parts.insert(parts.index { |type, _| type == 'IDAT' }, ['tRNS', '']) if clear && !parts.assoc('tRNS')
      png.byteslice(0, 8) + parts.map { |type, data| chunk(type, new[type] || data) }.join
    end

    # In grays, its light and dark stretched over the whole range so every
    # picture reads by them alone.
    def self.gray_png(png)
      repaint(png) do |colors, alphas, count|
        light = colors.map { |r, g, b| r * 0.35 + g * 0.5 + b * 0.15 }
        solid = count.each_index.select { |i| alphas[i] > 200 && count[i].positive? }.sort_by { |i| light[i] }
        low = share(solid, light, count, 0.08) || 0.0
        high = [share(solid, light, count, 0.93) || 255.0, low + 40].max
        [light.map { |v| (((v - low) / (high - low)).clamp(0.0, 1.0)**0.8 * 255).round }]
      end
    end

    # As white ink, its darks see-through: for the statuses, which are small
    # and take a color of their own (straight grays are too dim there).
    def self.white_png(png)
      repaint(png) do |colors, alphas, count|
        light = colors.map { |r, g, b| r * 0.3 + g * 0.55 + b * 0.15 }
        vivid = colors.each_with_index.map { |rgb, i| [light[i], rgb.max * 0.5].max } # a deep red or blue is not a dark
        solid = count.each_index.select { |i| alphas[i] > 200 && count[i].positive? && light[i] > 45 }.sort_by { |i| vivid[i] }
        high = (share(solid, vivid, count, 0.85) || 190).clamp(100, 190)
        clear = colors.each_index.map do |i|
          ink = ((light[i] - 30) / 34.0).clamp(0.0, 1.0)
          (alphas[i] * ink * ink * (3 - 2 * ink) * (0.62 + 0.38 * ((vivid[i] - 60) / (high - 60.0)).clamp(0.0, 1.0))).round
        end
        [Array.new(colors.size, 255), clear]
      end
    end

    # As light as the color is, a little lifted: for the bars, which are compared with each other.
    def self.plain_gray_png(png)
      repaint(png) { |colors, _, _| [colors.map { |r, g, b| (r * 0.37 + g * 0.504 + b * 0.199).round.clamp(0, 255) }] }
    end

    # How light the pixel is that this share of the solid ones are darker than.
    def self.share(solid, light, count, part)
      left = solid.sum { |i| count[i] } * part
      light[solid.find { |i| (left -= count[i]).negative? } || solid.last || (return nil)]
    end

    # @return [Array<Array(String, String)>] a PNG's chunks: type, data
    def self.chunks(png)
      at = 8
      out = []
      while at < png.bytesize
        size = png.byteslice(at, 4).unpack1('N')
        out << [png.byteslice(at + 4, 4), png.byteslice(at + 8, size)]
        at += size + 12
      end
      out
    end

    def self.chunk(type, data) = [data.bytesize].pack('N') + type.b + data.b + [Zlib.crc32(type.b + data.b)].pack('N')
  end

  # --- which picture a status, effect or spell has, by name -----
  module LichArt
    # The seven armor skills, by number and name, each with a picture of its own.
    ARMOR = {
      9504 => ['Armor Support', 'armored_support'], 9505 => ['Armored Evasion', 'armored_evasion'],
      9506 => ['Armored Casting', 'armored_casting'], 9507 => ['Armored Fluidity', 'armored_fluidity'],
      9508 => ['Armored Stealth', 'armored_stealth'], 9509 => ['Armor Reinforcement', 'armor_reinforcement'],
      9510 => ['Armor Blessing', 'armor_blessing']
    }.freeze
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
    }.merge(ARMOR.values.to_h).freeze
    # The same, by lower-case name, for names the game sends with a count or
    # time after them ("Hypothermia (3) 1 mins", "Demoralized (-1)").
    EFFECT_KEYS = EFFECTS.transform_keys(&:downcase).freeze
    # Active spells the effects list shows, by number.
    SPELLS = { 506 => 'celerity', 515 => 'rapid_fire', 1035 => 'song_of_tonis', 1212 => 'shroud_of_deception',
               140 => 'wall_of_force', 919 => 'wizard_s_shield', 240 => 'magic_shield' }
             .merge(ARMOR.transform_values(&:last)).freeze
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
  end

  # The professions with a picture, by name; nil for anyone whose is not known.
  module ProfArt
    SLUGS = %w[bard cleric empath monk paladin ranger rogue sorcerer warrior wizard].freeze

    def self.slug(prof)
      s = prof.to_s.downcase
      SLUGS.include?(s) ? s : nil
    end
  end

  # --- the status pictures (pictures/status) ---------------------------------
  # The statuses, effects, professions, counters and roundtimes, in full
  # color, and as white ink on nothing for grayscale.
  module StatusArt
    SPECS = { 'claw.creature' => 'creature', 'hazard.hazard' => 'hazard', 'alien.alien' => 'empyrean', 'saucer.saucer' => 'skyship',
              'portal.onslaught' => 'onslaught', 'person.unknown' => 'unknown_player' }.freeze
    # Effects that go by another's name in LichArt but have a picture of their own.
    EFFECTS = { 'Next Group Bounty' => 'next_group_bounty' }.freeze

    # The picture's name; Other debuff or Other buff for what has none.
    def self.pick(spec, slug: nil, prof: nil, name: nil)
      [EFFECTS[name], ("prof_#{prof}" if prof), slug, LichArt.for_spec(spec), SPECS[spec]].find { |n| n && Pictures.have?('status', n) } ||
        (spec.to_s.end_with?('.debuff') ? 'other_debuff' : 'other_buff')
    end

    # Its file and tint, as the window drawing now shows it. In grayscale it is
    # the white picture (straight grays are too dim to read at this size); ink
    # gives that one a color of its own.
    # @return [Hash] for an image layer
    def self.image(src, name, ink: nil)
      return { src: Pictures.url(src, 'status', name) } unless Lode.mono? && Pictures.gray?('status', name)

      { src: Pictures.url(src, 'status', name, gray: true), tint: ink || MONO_INK }
    end
  end

  # --- a creature without a picture (pictures/unknown) -------------
  # A shadow of its build, as large as a creature is: each faces right, and
  # left in the one named _left.
  module UnknownArt
    # What a word of its name says. Its last word is asked first, which says what it is (a ghost wolf is a beast).
    WORDS = {
      'ghost'     => /\b(?:ghosts?|ghostly|spirits?|spectres?|spectral|wraiths?|phantoms?|phantasm\w*|shades?|apparitions?|banshees?|souls?|ethereal|wisps?)\b/,
      'undead'    => /\b(?:zombies?|skeletons?|skeletal|corpses?|ghouls?|mummy|mummies|wights?|ghasts?|revenants?|lich|liches|undead|rotting|rotted|decay\w*|putr\w+|cadavers?|cadaverous)\b/,
      'spider'    => /\b(?:spiders?|arachnids?|scorpions?|spinners?|tarantulas?|webspinners?)\b/,
      'insect'    => /\b(?:insects?|ants?|beetles?|wasps?|hornets?|mosquitos?|mosquitoes|kiramon|kresh|mantis|roach\w*|locusts?|moths?|fly|flies|centipedes?)\b/,
      'crab'      => /\b(?:crabs?|lobsters?|crayfish|veaba)\b/,
      'snake'     => /\b(?:snakes?|vipers?|cobras?|rattlesnakes?|serpents?|asps?|adders?|pythons?|sidewinders?|moccasins?|eels?|basilisks?)\b/,
      'worm'      => /\b(?:worms?|grubs?|maggots?|leech\w*|crawlers?|wormlings?|larvae?|slugs?|caedera|roa'?ter|tentacles?)\b/,
      'bird'      => /\b(?:birds?|eagles?|hawks?|owls?|vultures?|ravens?|crows?|rocs?|raptors?|phoenix|firebirds?|bats?|harpy|harpies|falcons?|valravns?|griffins?|griffons?|grifflets?|cockatrices?|drakes?|wyrms?|wyverns?|dragons?)\b/,
      'lizard'    => /\b(?:lizards?|crocodiles?|alligators?|salamanders?|geckos?|tegus?|newts?|toads?|frogs?|turtles?|tortoises?|burgees?|thraks?)\b/,
      'plant'     => /\b(?:trees?|treekin|shrubs?|bush|bushes|vines?|creepers?|plants?|fungus|fungi|mushrooms?|shoots?|moulis|darkwoode|tumbleweeds?|roots?|thorns?|brambles?)\b/,
      'ooze'      => /\b(?:oozes?|oozelings?|slimes?|slush|jelly|jellies|puddings?|puddles?|mass|blobs?|sludges?)\b/,
      'elemental' => /\b(?:elementals?|flames?|embers?|vortex|vorteces?|vortece|infernos?|whirlwinds?)\b/,
      'golem'     => /\b(?:golems?|constructs?|gargoyles?|grotesques?|statues?|automatons?|sentinels?|colossus|juggernauts?)\b/,
      'brute'     => /\b(?:trolls?|ogres?|giants?|gigas|titans?|cyclops|yetis?|krags?|minotaurs?|apes?|gorillas?|ettins?|wendigos?|behemoths?|hulks?|fiends?|demons?|abyran\w*|oculoths?|vruuls?)\b/,
      'beast'     => /\b(?:wolf|wolves|hounds?|dogs?|mastiffs?|wargs?|direwol\w+|bears?|cats?|lions?|tigers?|panthers?|leopards?|pumas?|cougars?|lynx|bobcats?|boars?|hogs?|swine|warthogs?|rats?|rodents?|weasels?|wolverines?|badgers?|horses?|warhorses?|steeds?|mares?|stags?|elks?|deer|caribou|goats?|sheep|roltons?|gaks?|urghs?|relnaks?|velnalins?|mammoths?|mastodons?|squirrels?|monkeys?|coyotes?|manticores?|chimeras?|beasts?|packmothers?|fox|foxes)\b/
    }.freeze
    # Lich's word for a kind's body, where its name says nothing.
    TYPES = { 'quadruped' => 'beast', 'avian' => 'bird', 'arachnid' => 'spider', 'insect' => 'insect', 'ophidian' => 'snake', 'worm' => 'worm',
              'plantlife' => 'plant', 'globoid' => 'ooze', 'crustacean' => 'crab', 'elemental' => 'elemental' }.freeze
    USUAL = 'person'.freeze # most of what walks in has two legs

    @sizes = {}

    # @param name [String] the creature's, as the game has it
    # @param type [String, nil] its body, when Lich knows its kind
    # @return [String] which shadow it is
    def self.pick(name, type = nil)
      words = name.to_s.downcase.tr('_-', ' ')
      by_word(words[/\S+\z/]) || TYPES[type.to_s.downcase] || by_word(words) || USUAL
    end

    def self.by_word(words) = words && WORDS.find { |_, says| words.match?(says) }&.first

    # A shadow's picture for a page, with its size.
    # @return [Array(String, Integer, Integer), nil] nil without pictures, or when this one is not there
    def self.image(src, shape, left: false)
      name = left ? "#{shape}_left" : shape.to_s
      return unless src[:pics] && Pictures.have?('unknown', name)

      w, h = (@sizes[name] ||= File.binread(File.join(Pictures::DIR, 'unknown', "#{name}.png"), 24).unpack('x16NN'))
      [Pictures.url(src, 'unknown', name, gray: Lode.mono?), w, h]
    end
  end

  # --- the hotbars' pictures (pictures/hotbar) -------------------
  # One for every spell, maneuver, stance and basic button. A button without
  # one shows its drawn picture (Line).
  module HotArt
    SAME = { 'c_sbash' => 's_bash' }.freeze # one move in two lists

    # A drawn picture's name ("s901", "c_feint", "heal", "kill") as the set has it.
    def self.name_of(drawn)
      @spells ||= HOT_SPELL_DRAWN.to_h { |num, spec| [spec.split('.').first, num.to_s] }
      name = drawn.to_s
      SAME[name] || @spells[name] || name
    end

    def self.have?(drawn) = Pictures.have?('hotbar', name_of(drawn))

    # Its picture in full color, or in grayscale (made in data/lode), never
    # tinted; nil when it has none.
    def self.url(src, drawn, gray: false)
      return CustomArt.url(src, drawn, gray: gray) if drawn.to_s.start_with?(CustomArt::PRE)
      return unless have?(drawn)

      Pictures.url(src, 'hotbar', name_of(drawn), gray: gray)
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
