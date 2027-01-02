# The hotbars' icons.

module Lode
  # --- the hotbars' icons ----------------------------------------------------
  # What a button can show when its bar is on icons, by name:
  # [what the box calls it, its status picture or nil, its spell or button picture and color,
  # what the box calls the status picture].
  HOT_ART = {
    sword: ['Dagger', 'spirit_strike', 'dagger.rogue', 'Sword'], swords: ['Crossed swords', 'prof_warrior', 'swords.warrior'],
    claws: ['Claws', 'creature', 'claw.creature'], target: ['Crosshair', 'vulnerable', 'cross_hair.debuff', 'Target'],
    shield: ['Shield', 'hardened', 'shield.armor'], ward: ['Magic shield', 'magic_shield', 'shield.spell'],
    star: ['Pentagram', 'wizard_s_shield', 'hex.sorcerer', 'Star ward'], armor: ['Crest shield', 'armor_support', 'crest.armor', 'Armor'],
    wall: ['Wall', 'wall_of_force', 'wall.spell'], balance: ['Scales', 'off_balance', 'scales.treasure'],
    speed: ['Speed', 'celerity', 'haste.spell'], arrows: ['Arrows', 'rapid_fire', 'bow.ranger'],
    clock: ['Clock', 'roundtime', 'watch.spell'], fire: ['Fire', 'burning', 'flame.debuff'],
    blaze: ['Burst', 'immolation', 'burst.hazard', 'Burning figure'], bolt: ['Lightning', 'paralysis', 'bolt.stun'],
    ice: ['Ice', 'frozen', 'flake.frozen'], rock: ['Crystal', 'earthen_fury', 'gem.codex', 'Rock'],
    sun: ['Sun', 'doom_sign', 'sun.hazard'], magic: ['Sparkle', 'recently_dispelled', 'sparkle.spell', 'Magic'],
    swirl: ['Spiral', 'corrupt_essence', 'spiral.sorcerer', 'Swirl'], rings: ['Target', 'vertigo', 'target.frozen', 'Rings'],
    static: ['Zigzags', 'interference', 'static.web', 'Static'], sound: ['Sound', 'sounds', 'sound.spell'],
    mute: ['No speech', 'silence', 'mute.debuff'], music: ['Music', 'song_of_tonis', 'note.spell'],
    calm: ['Moon', 'calm', 'moon.calm', 'Lotus'], lotuses: ['Lotus', 'mass_calm', 'lotus.calm', 'Lotuses'],
    sleep: ['Sleep', 'sleep', 'zzz.sleep'], rage: ['Rage', 'frenzy', 'rage.debuff'],
    fear: ['Purple skull', 'terror', 'skull.sorcerer', 'Fear'], chain: ['Chain', 'bound', 'chain.held'],
    web: ['Web', 'webbed', 'web.web'], roots: ['Roots', 'rooted', 'roots.prone'],
    stars: ['Seeing stars', 'stun', 'stars.stun'], hidden: ['Struck eye', 'hidden', 'unseen.hidden', 'Unseen'],
    masks: ['Mask', 'shroud_of_deception', 'mask.hidden', 'Masks'], eye: ['Eye', 'blinded', 'eye.hidden'],
    wings: ['Wings', 'flight', 'wing.spell'], heal: ['Healing', 'prof_empath', 'mend.empath'],
    hearts: ['Hearts', 'sympathy', 'hearts.empath'], heartbreak: ['Broken heart', 'demoralized', 'heartbreak.debuff'],
    bone: ['Bone', 'amputated', 'bone.dead'], crutch: ['Hand', 'limb_favored', 'hand.empath', 'Crutch'],
    mind: ['Head', 'mindwipe', 'head.empath', 'Mind'], organ: ['Lungs', 'overexerted', 'lungs.empath', 'Organs'],
    blood: ['Blood', 'bleeding', 'drop.debuff'], germ: ['Disease', 'disease', 'plague.debuff'],
    poison: ['Poison', 'poisoned', 'vial.debuff'], rot: ['Withered leaf', 'decay', 'leaf.codex', 'Decay'],
    skull: ['Skull', 'dead_creature', 'skull.dead'], skulls: ['Red skull', 'expose_weakness', 'skull.debuff', 'Cracked skulls'],
    herb: ['Leaf', 'tangleweed', 'leaf.buff', 'Thorns'], food: ['Mushroom', 'nature_s_decay', 'mushroom.prone', 'Mushrooms'],
    incense: ['Urn', 'ethereal_censer', 'urn.buff', 'Incense'], chest: ['Treasure chest', 'loot_boost', 'chest.treasure'],
    sack: ['Sack', 'loot_boost', 'sack.treasure'], coin: ['Coin', 'loot_boost', 'coin.treasure'], gem: ['Gem', 'hardened', 'gem.gem'],
    book: ['Book', 'prof_sorcerer', 'book.codex'], wand: ['Wand', 'prof_wizard', 'wand.spell'], cross: ['Cross', 'prof_cleric', 'cross.cleric'],
    crest: ['Crest', 'prof_paladin', 'crest.paladin'], people: ['Person', 'grouped', 'person.unknown', 'People'],
    bounty: ['Looking glass', 'next_bounty', 'lens.gem', 'Bounty'], compass: ['Compass', 'next_bounty', 'compass.cooldown'],
    hazard: ['Warning', 'hazard', 'hazard.hazard'],
    troll: ['Troll', nil, 'troll.alien'],
    lion: ['Lion', nil, 'lion.spell'],
    imp: ['Fire spirit', nil, 'fire_spirit.debuff'],
    reaper: ['Reaper', nil, 'reaper.spell'],
    plague: ['Plague doctor', nil, 'plague_mask.alien'],
    cup: ['Snake and cup', nil, 'antidote.alien'],
    fly: ['Fly', nil, 'fly_shield.spell'],
    storm: ['Storm cloud', nil, 'storm.debuff'],
    dove: ['Dove', nil, 'dove.debuff'],
    bread: ['Bread', nil, 'bread.stun'],
    lantern: ['Lantern', nil, 'lantern.stun'],
    breath: ['Breath', nil, 'breathe.spell'],
    tent: ['Tent', nil, 'tent.stun'],
    bound: ['Bound figure', nil, 'bound.debuff'],
    hero: ['Hero', nil, 'hero.spell'],
    scream: ['Scream', nil, 'panic.debuff'],
    focus: ['Meditation', nil, 'focus.spell'],
    runner: ['Leap', nil, 'adrenal.stun'],
    plant: ['Herb', nil, 'herb.stun'],
    anvil: ['Anvil', nil, 'bloodsmith.stun'],
    cocoon: ['Cocoon', nil, 'cocoon.alien'],
    hands: ['Light in hands', nil, 'light_in_hands.debuff'],
    gate: ['Gate', nil, 'spirit_gate.stun'],
    scry: ['Crystal ball', nil, 'scry.stun'],
    wading: ['Walk on water', nil, 'water_walk.stun'],
    knife: ['Knife', nil, 'knife.prone'], broom: ['Broom', nil, 'broom.codex'], paw: ['Paw', 'riding', 'paw.prone'],
    pulse: ['Pulse', nil, 'pulse.empath'], ghost: ['Ghost', nil, 'ghost.web'], hammer: ['Hammer', nil, 'hammer.debuff'],
    cycle: ['Cycle', nil, 'cycle.buff'], swap: ['Swap', nil, 'swap.buff'], up: ['Up arrow', nil, 'up.treasure'],
    knot: ['Linked rings', nil, 'knot.empath'], freed: ['Broken chain', nil, 'broken_chain.buff'],
    globe: ['Globe', nil, 'globe.gem'], play: ['Play', nil, 'play.buff'], keys: ['Keyboard', nil, 'keys.wizard'],
    temple: ['Temple', nil, 'temple.treasure'], candle: ['Candle', nil, 'candle.hazard'],
    wave: ['Waves', nil, 'wave.frozen'], fog: ['Fog', nil, 'fog.web']
  }.freeze
  HOT_STANCE_ART = { 'offensive' => :swords, 'advance' => :speed, 'forward' => :arrows, 'neutral' => :balance, 'guarded' => :ward,
                     'defensive' => :shield }.freeze
  HOT_STANCE_CAPS = { 'offensive' => 'OFFENSE', 'defensive' => 'DEFENSE' }.freeze # short enough for a tile
  HOT_KIND_ART = { attack: :blaze, ward: :ward, boost: :sun, help: :magic }.freeze
  # A spell's own; any other goes by what it is for (HOT_KIND_ART).
  HOT_SPELL_ART = {
    101 => :shield, 102 => :ward, 103 => :star, 104 => :germ, 105 => :poison, 106 => :incense, 107 => :armor, 108 => :stars, 109 => :eye,
    110 => :balance, 111 => :imp, 112 => :wading, 113 => :plague, 114 => :cup, 115 => :coin, 116 => :scry, 117 => :sword, 118 => :web,
    119 => :magic, 120 => :masks, 125 => :storm, 130 => :gate, 135 => :hands, 140 => :wall,
    201 => :dove, 202 => :ward, 203 => :bread, 204 => :hidden, 205 => :lantern, 206 => :book, 207 => :breath, 208 => :swirl, 209 => :chain,
    210 => :mute, 211 => :lion, 212 => :static, 213 => :tent, 214 => :bound, 215 => :hero, 216 => :rage, 217 => :static,
    218 => :people, 219 => :star, 220 => :temple, 225 => :wings, 230 => :skulls, 240 => :sword,
    1101 => :heal, 1102 => :crutch, 1103 => :bolt, 1104 => :mind, 1105 => :organ, 1106 => :bone, 1107 => :runner, 1108 => :scream,
    1109 => :focus, 1110 => :heartbreak, 1111 => :crutch, 1112 => :bolt, 1113 => :mind, 1114 => :organ, 1115 => :rot, 1116 => :clock,
    1117 => :people, 1118 => :plant, 1119 => :armor, 1120 => :hearts, 1125 => :troll, 1130 => :blaze, 1135 => :anvil, 1150 => :cocoon
  }.freeze
  HOT_BARS = %w[hotbar hotmagic].freeze
  # The bars and FAVORITES, which holds buttons of both and none of its own.
  # The magic bar's other circles as bars of their own (your profession's second and third), off the magic bar while they show.
  HOT_SPLITS = %w[hotmagic2 hotmagic3].freeze
  HOT_PARTS = (HOT_BARS + ['hotfav'] + HOT_SPLITS).freeze
  # The usual icons' colors say what a button is for: red attacks, yellow
  # is utility, blue buffs and green heals. [the line over it, by the icon's color]
  HOT_USE_LINES = { 'debuff' => [214, 92, 92], 'stun' => [232, 196, 64], 'spell' => [96, 150, 224], 'alien' => [96, 190, 110] }.freeze
  HOT_STANCE_DRAWN = { 'offensive' => 'swords.spell', 'advance' => 'advance.spell', 'forward' => 'forward.spell', 'neutral' => 'neutral.spell',
                       'guarded' => 'guarded.spell', 'defensive' => 'hunker.spell' }.freeze
  # A spell with no icon of its own, by its type.
  HOT_KIND_DRAWN = { attack: 'burst.debuff', ward: 'shield.spell', boost: 'up.spell', help: 'sparkle.stun' }.freeze
  # A spell's usual picture, by what the spell is for.
  HOT_SPELL_DRAWN = {
    'debuff' => { 110 => 'falling', 111 => 'fire_spirit', 118 => 'web_spider', 119 => 'spirit_leaves', 125 => 'storm', 135 => 'light_in_hands', 201 => 'dove',
                  208 => 'spell_thief', 210 => 'sewn_mouth', 212 => 'swarmed_head', 214 => 'bound', 216 => 'rage', 217 => 'swarm_many', 230 => 'spirit_torn',
                  1106 => 'bone_break', 1108 => 'panic', 1110 => 'assault', 1115 => 'wither', 1117 => 'linked', 1120 => 'sympathy' },
    'stun'   => { 108 => 'dazed', 109 => 'unseen_figure', 112 => 'water_walk', 116 => 'scry', 130 => 'spirit_gate', 203 => 'bread', 204 => 'closed_eye',
                  205 => 'lantern', 206 => 'tend_book', 209 => 'web_cut', 213 => 'tent', 218 => 'servant', 220 => 'temple', 225 => 'travel', 1107 => 'adrenal',
                  1118 => 'herb', 1135 => 'bloodsmith' },
    'spell'  => { 101 => 'ward_one', 102 => 'air_wall', 103 => 'wing_shield', 104 => 'fly_shield', 105 => 'snake_shield', 106 => 'hidden_by_fog',
                  107 => 'ward_two', 115 => 'nimbus', 117 => 'guided_blade', 120 => 'lesser_god', 140 => 'force_wall', 202 => 'spirit_shield', 207 => 'breathe',
                  211 => 'lion', 215 => 'hero', 219 => 'spell_bounce', 240 => 'reaper', 1109 => 'focus', 1119 => 'will', 1130 => 'intense' },
    'alien'  => { 113 => 'plague_mask', 114 => 'antidote', 1101 => 'heal', 1102 => 'arm', 1103 => 'nerves', 1104 => 'head', 1105 => 'ribs',
                  1116 => 'quick_heal', 1125 => 'troll', 1150 => 'cocoon' }
  }.flat_map { |color, list| list.map { |num, glyph| [num, "#{glyph}.#{color}".freeze] } }.to_h.merge(Line::USES.select { |id, _| id.match?(/\A\d/) }.to_h { |id, use| [id.to_i, "#{Line.name_of(id)}.#{use}".freeze] }).freeze
  HOT_PLAIN = { script: 'play.stun', macro: 'keys.stun' }.freeze # a command of your own: utility

  # The pictures drawn when the window opens: those LODE has no painted one for.
  def self.hot_lines
    (HOT_ART.values.filter_map { |a| a[2] unless a[1] } + HOT_KIND_DRAWN.values + HOT_PLAIN.values)
      .map { |spec| spec.split('.').first }.uniq.reject { |name| HotArt.have?(name) } << 'ring'
  end

  # The icons to pick from: only those with a picture in the art.
  HOT_PICKS = HOT_ART.select { |_, a| a[1] || HotArt.have?(a[2].split('.').first) }.freeze

  # The picker's headings, as the bars show them: [[title, [[drawn, name], ...]], ...].
  HOT_CIRCLE_NAMES = { 1 => 'MINOR SPIRIT', 2 => 'MAJOR SPIRIT', 3 => 'CLERIC', 4 => 'MINOR ELEMENTAL', 5 => 'MAJOR ELEMENTAL', 6 => 'RANGER',
                       7 => 'SORCERER', 9 => 'WIZARD', 10 => 'BARD', 11 => 'EMPATH', 12 => 'MINOR MENTAL', 16 => 'PALADIN' }.freeze
  # The Custom Hotbars pictures first, when there are any (CustomArt).
  def self.hot_pic_groups = CustomArt.groups + hot_usual_groups

  def self.hot_usual_groups
    @hot_usual_groups ||= begin
      usual = [['kill.debuff', 'Kill'], ['sacrifice.debuff', 'Sacrifice'], *HOT_STANCE_DRAWN.map { |st, d| [d, "Stance #{st}"] }, ['skin.stun', 'Skin'], ['loot.stun', 'Loot'],
               ['loot_all.stun', 'Loot all'], *HOT_SNEAKS.map { |k, n| [hot_art(k.delete_prefix('hot_')), n] }, [HOT_PLAIN[:script], 'A script'], [HOT_PLAIN[:macro], 'A macro']]
      names = HOT_MOVES.keys.each_with_object({}) do |letter, out|
        mod = safely('technique names', nil) { hot_module(letter) } or next
        mod.lookups.each { |row| out["#{letter}_#{row[:short_name]}"] = row[:long_name].to_s.delete_prefix('covert_art_').split('_').map(&:capitalize).join(' ') }
      end
      moves = HOT_MOVES.map do |letter, (title, _)|
        ids = Line::USES.keys.select { |id| id.start_with?("#{letter}_") }
        [title, ids.map { |id| [hot_art(id), names[id] || id.delete_prefix("#{letter}_").capitalize] }.sort_by(&:last)]
      end
      spells = HOT_SPELL_DRAWN.keys.group_by { |n| n / 100 }.sort.map do |circle, nums|
        [HOT_CIRCLE_NAMES[circle] || "CIRCLE #{circle}", nums.sort.map { |n| [HOT_SPELL_DRAWN[n], "#{n} #{safely('spell name', nil) { (Spell[n] || HOT_UNLISTED[n])&.then { |s| hot_spell_name(s) } }}".strip] }]
      end
      ([['HOTBAR', usual.select(&:first)]] + moves + spells).map { |title, list| [title, list.select { |d, _| hot_pic_url({ prefix: '', pics: '' }, d) }] }.reject { |_, list| list.empty? }.freeze
    end
  end

  def self.hot_pic_set = (@hot_pic_set ||= hot_usual_groups.flat_map { |_, list| list.map(&:first) }.to_h { |d| [d, true] })

  # A saved picture ('p:heal.alien') as its drawn name, nil for none.
  def self.hot_pic(value)
    v = value.to_s
    v.start_with?('p:') && (hot_pic_set.key?(v[2..]) || (v.match?(CustomArt::SAVED) && CustomArt.name_of(v[2..].delete_suffix('.stun')))) ? v[2..] : nil
  end

  # An icon as a button keeps it, '' for none: one of the Custom Hotbars pictures also
  # while it is not here, so it shows again once they are downloaded.
  def self.hot_icon_kept(value) = hot_pic(value) || value.to_s.match?(CustomArt::SAVED) ? value.to_s : hot_icon_key(value).to_s

  # Its name, for the box and tips.
  def self.hot_pic_name(drawn) = hot_pic_groups.each { |_, list| list.each { |d, n| return n if d == drawn } } && drawn.to_s

  # Its picture in full color ('kill.debuff': the picture is kill, the rest its use). Nil when
  # there is none: Lich takes no page that names a missing one.
  def self.hot_pic_url(src, drawn)
    name = drawn.split('.').first
    HotArt.url(src, name) || (src[:prefix] + Line.file_name(name) if hot_lines.include?(name))
  end

  # A saved icon ('fire', or 'd:fire' from before) as its HOT_ART name, nil for none.
  def self.hot_icon_key(value) = HOT_PICKS.key?(k = value.to_s.delete_prefix('d:').to_sym) ? k : nil

  # The customize box's icons.
  def self.hot_icon_choices = HOT_PICKS.map { |k, a| { value: k.to_s, label: a[3] || a[0] } }.sort_by { |o| o[:label] }

  def self.hot_time_color(cooling, light)
    if light then cooling ? rgb(160, 60, 0) : rgb(110, 76, 0)
    else cooling ? rgb(240, 150, 90) : GOLD
    end
  end
end
