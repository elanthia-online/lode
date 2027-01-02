# frozen_string_literal: true

require 'socket'
require 'tmpdir'
require_relative '../spec_helper'

# Spec for lode.lic. The script draws one Lich WebUI page from a
# model (plain hashes built from the game each tick). Its files are loaded
# here, without the entry point that opens the window, and every
# page is built through the REAL lich-5 WebUI TreeBuilder from the local or
# CI-pinned checkout (see lich5_path in spec_helper.rb). TreeBuilder#build
# validates the whole tree against the WebUI schema exactly as a live
# refresh does, and one bad value (a negative width, a nil text) refuses
# the entire page, so "it builds" is the point. Every top-level name the
# script defines starts with LODE or LODE_. Without a checkout the
# examples skip.
module LodeSpec
  SOURCE_PATH = find_lic_source('lode.lic', from: __dir__)
  SOURCE = File.read(SOURCE_PATH)
  FILES_DIR = File.join(File.dirname(SOURCE_PATH), 'lode')
  require File.join(FILES_DIR, 'load')
  CODE = LodeFiles::ORDER.map { |file| File.read(File.join(FILES_DIR, "#{file}.rb")) }.join("\n")

  def self.load_webui
    root = lich5_path
    return false unless root && File.exist?(File.join(root, 'lib/webui.rb'))

    require File.join(root, 'lib/webui')
    true
  rescue LoadError => e
    warn "lode_spec: lich-5 WebUI did not load: #{e.message}"
    false
  end

  WEBUI = load_webui
  # On a runner the checkout is always there: a WebUI that did not load is a
  # broken setup, and skipping would pass with almost nothing run.
  raise 'lode_spec: lich-5 WebUI did not load (LICH5_PATH, or a gem missing from the Gemfile)' if ENV['CI'] && !WEBUI
  LodeFiles.load_all if WEBUI && !defined?(::Lode)
  # A new character's empty settings store, inside the module (found before any
  # top-level CharSettings), so the saved defaults and migrations run as on a
  # first start.
  ::Lode.const_set(:CharSettings, { settings: {} }) if WEBUI && !::Lode.const_defined?(:CharSettings, false)
  ART_DIR = Dir.mktmpdir('lode_spec')

  def self.suite = ::Lode

  # The art the script draws for itself on first run (no optional packs).
  def self.art
    @art ||= suite::Art.ensure(ART_DIR, doll: nil).transform_values { |n| "/files/t/#{n}" }.merge(prefix: '/files/t/', pics: '/files/p/')
  end

  # A character who just logged in: nothing known yet.
  def self.fresh_model(**extra)
    { scale: 1.0, show: {}, today: 0, per_hour: 0, pulse: 0, room: nil, silver: 0, bounty: 0,
      health: [0, 0], mana: [0, 0], stamina: [0, 0], spirit: [0, 0], atp_next: 0, atp_total: 0,
      tp_value: 0, tp_text: '', mind_value: 0, mind_text: '', stance_value: 0, stance_text: '',
      enc_value: 0, enc_text: '', percentcap: 0.0, resources: nil, essence: nil, wounds: {},
      background: '#1b212d', design: 'l6', suite: {} }.merge(extra)
  end

  STATUSES = %w[stunned prone webbed asleep calmed frozen held].freeze
  BADGES = %w[bolt.stun down.prone web.web zzz.sleep moon.calm flake.frozen chain.held].freeze

  # A busy room: a fight, a group, wounds and effects.
  def self.busy_model(**extra)
    creature = lambda do |id, name, noun, target, statuses = [], badges = []|
      { id: id, name: name, full: name, noun: noun, icon: 'claw.creature', fam: 'troll', statuses: statuses,
        badges: badges, badge_emojis: [], badge_lich: [], hp: [40, 100], target: target, dead: false }
    end
    fresh_model(
      room: 1, health: [150, 300], mana: [20, 200], stamina: [90, 120], spirit: [8, 10],
      stance_value: 100, stance_text: 'defensive', mind_value: 40, mind_text: 'becoming numbed',
      wounds: { 'head' => [2, 0], 'leftArm' => [0, 3], 'rightLeg' => [1, 1] },
      suite: {
        hands: [['RIGHT', 'a steel broadsword', nil], ['LEFT', 'a wooden shield', nil], ['PREP', nil, nil]],
        room: { lich: '1', uid: '100', title: 'A Clearing', exits: %w[n s e w], extra: '' },
        players: { count: 2, list: [
          { name: 'Adventurer', icon: 'cross.cleric', prof: 'cleric', badges: [], group: true, tip: 'Adventurer - Cleric' },
          { name: 'Healer', icon: 'mend.empath', prof: 'empath', badges: ['bolt.stun'], group: false, tip: 'Healer - Empath' }
        ] },
        creatures: { counts: [['claw.creature', 3, 'Creatures'], ['hazard.hazard', 0, 'No hazards'], ['skull.dead', 1, 'Dead']],
                     lines: [],
                     list: [creature.('1', 'a cave troll', 'troll', true, STATUSES, BADGES),
                            creature.('2', 'a very long-named grizzled mountain troll chieftain', 'chieftain', false, %w[prone], %w[down.prone]),
                            creature.('3', 'a hill troll', 'troll', false),
                            { id: '4', name: 'a forest troll', noun: 'troll', icon: 'skull.dead', statuses: ['dead'], badges: [],
                              hp: nil, target: false, dead: true }] }
      }
    ).merge(extra)
  end

  # Builds the page as Lich::WebUI does on refresh; raises on any schema fault.
  def self.build(model, window: [1500, 900])
    tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                      root_props: { bare: true, theme: :dark, size: window })
    suite.render(tb, { window: window }.merge(model), art, Queue.new)
    tb.build
  end

  # Every layer of every composite on the validated page.
  def self.layers(model, window: [1500, 900])
    build(model, window: window).each.select { |c| c.type.to_s == 'composite' }.flat_map { |c| Array(c.props[:layers]) }
  end
end

# Invented settings, shaped as Saga writes them.
module LodeSpec
  def self.saga_export(**over)
    panel = ->(*tabs) { { 'tabIds' => tabs, 'activeTabId' => tabs[0] } }
    cell = ->(i, x, y, w, h) { { 'i' => i, 'x' => x, 'y' => y, 'w' => w, 'h' => h } }
    {
      'character'         => 'tester|GSIV',
      'globals'           => { 'display' => { 'reconnectAutomatically' => false } },
      'characterSettings' => {
        'layout' => {
          'gridCols' => 200, 'hiddenTabs' => %w[death room], 'mapDetached' => false,
          'panels' => { 'a' => panel.('story'), 'b' => panel.('command'), 'c' => panel.('thoughts', 'speech', 'death', 'room'), 'd' => panel.('canvas:1'),
                        'e' => panel.('popup:x'), 'f' => panel.('almanac'), 'g' => panel.('popup:odd'), 'h' => panel.('combotimers') },
          'gridLayout' => [cell.('a', 50, 0, 100, 90), cell.('b', 50, 90, 100, 10), cell.('c', 150, 0, 50, 80), cell.('d', 0, 50, 50, 50),
                           cell.('e', 0, 0, 50, 25), cell.('h', 0, 25, 50, 25), cell.('g', 150, 80, 50, 20)],
          'rightPullGridLayout' => [cell.('f', 0, 0, 200, 40)], 'rightPullWidthFrac' => 0.4,
          'panelBgOverrides' => { 'c' => '#102030ff' }
        },
        'customPanels' => { 'canvas:1' => { 'canvasWidth' => 400, 'widgets' => [
          { 'widgetId' => 'doll', 'x' => 0, 'y' => 0, 'w' => 10, 'h' => 11 }, { 'widgetId' => 'compass', 'x' => 0, 'y' => 10, 'w' => 10, 'h' => 10 },
          { 'widgetId' => 'vital:health', 'x' => 10, 'y' => 0, 'w' => 10, 'h' => 2 }, { 'widgetId' => 'vital:mana', 'x' => 10, 'y' => 2, 'w' => 10, 'h' => 2 },
            { 'widgetId' => 'loadout:right', 'x' => 10, 'y' => 3, 'w' => 10, 'h' => 5 }
        ] } },
        'permanentPopups' => { 'popup:x' => { 'title' => 'Creatures here' }, 'popup:odd' => { 'title' => 'Moon phases' } },
        'fontPrefs' => { 'propFamily' => "Lora, 'Georgia', serif", 'propSize' => 18, 'propColor' => '#ffeedd', 'infoFamily' => 'Verdana', 'infoSize' => 12,
                         'infoColor' => '#aabbcc', 'monoFamily' => 'Consolas, monospace', 'panelBg' => '#0a0b0c80', 'linksEnabled' => false },
        'streamFontOverrides' => { 'speech' => { 'standard' => { 'color' => '#00ff00', 'size' => 24 } } },
        'displayPrefs' => { 'combineTimers' => true, 'timersShowBuffs' => false, 'hideStatusPrompt' => true, 'ignoresEnabled' => false },
        'macros' => {}, 'aliases' => [{}, {}],
        'scripts' => [{ 'name' => 'Greet someone', 'alias' => 'greet', 'body' => "put bow %1\nput smile" }],
        'scriptVariables' => { 'sack' => 'green sack', 'bad name' => 'x' }, 'scriptSignifier' => '.'
      }.merge(over)
    }
  end
end

RSpec.describe 'lode.lic' do
  before { skip 'needs a lich-5 checkout with WebUI (LICH5_PATH)' unless LodeSpec::WEBUI }
  before { allow(LodeSpec.suite::BattleArt).to receive(:all).and_return({}) } # no creature pictures, unless an example has some

  let(:spec) { LodeSpec }
  let(:suite) { LodeSpec.suite }

  before { allow(suite).to receive(:battle_rt).and_return({}) } # (no roundtime under BATTLE's doll, unless an example has one)

  describe 'source' do
    it 'keeps the header within the repository scan window' do
      head = LodeSpec::SOURCE.byteslice(0, 20_000)
      expect(head).to include("\n=end")
      expect(head).to match(/^\s*Version: \d+\.\d+\.\d+$/)
      expect(head).to match(/^\s*game: Gemstone$/)
    end

    it 'matches the VERSION constant to the header' do
      header = LodeSpec::SOURCE[/^\s*Version: (\S+)$/, 1]
      expect(suite::VERSION).to eq(header)
    end

    it 'loads every file in the folder, once' do
      found = Dir.glob('**/*.rb', base: LodeSpec::FILES_DIR).map { |file| file.delete_suffix('.rb') } - ['load']
      expect(LodeFiles::ORDER.sort).to eq(found.sort)
    end
  end

  describe 'pages' do
    it 'draws a fresh character with no art packs in every layout' do
      (['l6'] + suite::BOARD_KEYS).each do |design|
        expect { spec.build(spec.fresh_model(design: design)) }.not_to raise_error, design
      end
    end

    it 'draws a busy room in every layout' do
      (['l6'] + suite::BOARD_KEYS).each do |design|
        expect { spec.build(spec.busy_model(design: design)) }.not_to raise_error, design
      end
    end

    it 'draws statuses as icons, emoji and text at both ends of the text size' do
      %w[icons emoji text].product([0.75, 2.0]).each do |mode, font|
        expect { spec.build(spec.busy_model(icons: mode, font: font)) }.not_to raise_error, "#{mode} #{font}"
      end
    end

    it 'draws the largest icons and text in every layout and window without a negative size' do
      sizes = { effects: 72, creatures: 72, players: 72 }
      (['l6'] + suite::BOARD_KEYS).product([[1500, 900], [640, 480], [320, 240]], [0.75, 2.0]).each do |design, window, font|
        tag = "#{design} #{window.inspect} font #{font}"
        all = spec.layers(spec.busy_model(design: design, font: font, icon_sizes: sizes), window: window)
        expect(all.size).to be > 50, tag
        bad = all.select do |l|
          %i[w h].any? { |k| (v = l[k]).is_a?(Numeric) && v.negative? }
        end
        expect(bad).to be_empty, "#{tag}: #{bad.first.inspect}"
      end
    end

    it 'draws every paper doll choice' do
      suite::DOLL_CHOICES.each do |doll|
        %w[male female].each do |gender|
          expect { spec.build(spec.busy_model(doll: doll, gender: gender)) }.not_to raise_error, "#{doll} #{gender}"
        end
      end
    end
  end

  describe 'the target row' do
    let(:target) { spec.busy_model[:suite][:creatures][:list].first }

    def target_row(width, creature)
      layers = []
      suite.in_window('creatures') { suite.target_row(layers, spec.art, creature, 0, width) }
      layers
    end

    it 'shows every status it has room for and counts the rest' do
      suite.apply_icon_sizes(spec.busy_model)
      Thread.current[:lode_status] = 'icons'
      wide = target_row(600, target)
      expect(wide.count { |l| l[:kind] == :image && l[:w] == suite.target_badge_px }).to eq(LodeSpec::STATUSES.size)
      expect(wide.none? { |l| l[:kind] == :label && l[:text].to_s.start_with?('+') }).to be(true)

      narrow = target_row(190, target)
      more = narrow.find { |l| l[:kind] == :label && l[:text].to_s.start_with?('+') }
      shown = narrow.count { |l| l[:kind] == :image && l[:w] == suite.target_badge_px }
      expect(more).not_to be_nil
      expect(shown + more[:text].delete('+').to_i).to eq(LodeSpec::STATUSES.size)
    ensure
      Thread.current[:lode_status] = nil
    end

    it 'names every status in its tip' do
      tip = target_row(190, target).find { |l| l[:kind] == :region }[:label]
      LodeSpec::STATUSES.each { |s| expect(tip).to include(s) }
    end
  end

  describe 'the AS/CS/DS/TD part' do
    offense = <<~TXT.lines
      Adventurer, your offensive stats are as follows:
        Attack Strength (AS):
               Blunt: 593 / 207
           Spell Aim: 428
        Casting Strength (CS):
          Minor Spiritual: 453
    TXT
    defense = <<~TXT.lines
      Adventurer, your defensive stats are as follows:
        Evade, Block, Parry, and Defense Strength (DS):
          Melee:
            Total: 528 DS, 22% avoidance
          Spell:
            Total: 610 DS, 11% avoidance
          Ranged:
            Total: 575 DS, 11% avoidance
        Target Defense (TD) and Cast vs. Armor (CvA):
            Generic = TD: +300 - CvA: -6 == 306
    TXT

    let(:stats) { LodeCombatStats }

    before do
      stats.reset!
      stats.store(stats.parse_offense(offense), stats.parse_defense(defense), asked: true, stance: 0)
      stats.observe("You swing a mace at a troll!\n  AS: +832 vs DS: +300 with AvD: +1 + d100 roll: +5 = +538")
    end

    after do
      suite.settings.delete('combat-show')
      suite.settings.delete('combat-order')
      suite::COMBAT_SWITCHES.each_key { |k| suite.settings.delete(k) }
    end

    # The board with the part on it and its right-click menu.
    def board_page
      spec.build(spec.busy_model(l6: suite.l6_view, styles: suite.style_view, dialog: suite.dialog_view,
                                 suite: spec.busy_model[:suite].merge(combat: suite.combat_state)))
    end

    def menu_item(tree, key)
      menu = tree.each.find { |c| c.props[:key] == 'l6cm_bonuses' }
      menu&.children&.find { |c| c.props[:key] == key }
    end

    it 'shows the reading and the average of the rolls seen' do
      cs = suite.combat_state
      pas = cs[:items].find { |i| i[:short] == 'pAS' }
      expect(pas[:cur]).to eq('593')
      expect(pas[:avg]).to eq('832')
    end

    it 'draws in every show and order, and the menu marks the one in use' do
      suite::COMBAT_SHOWS.product(suite::COMBAT_ORDERS).each do |show, order|
        suite.combat_set('combat-show', show)
        suite.combat_set('combat-order', order)
        tree = nil
        expect { tree = board_page }.not_to raise_error, "#{show} #{order}"
        expect(menu_item(tree, "cshow_#{show}").props[:checked]).to be(true), "#{show} #{order}"
        expect(menu_item(tree, "corder_#{order}").props[:disabled]).to eq(show != 'both'), "#{show} #{order}"
      end
    end

    it 'has switches for shorthand names in more columns and for a line between each stat, both off at first' do
      draw = lambda do |w, h|
        l = []
        suite.combat_layers(l, spec.art, suite.combat_state, w, h)
        l
      end
      said = ->(l) { l.select { |ly| ly[:kind] == :label }.map { |ly| ly[:text] } }
      lines = ->(l) { l.select { |ly| ly[:kind] == :rectangle && ly[:color] == suite.track && (ly[:w] == 1 || ly[:h] == 1) } }
      plain = draw.(1600, 110)
      expect(said.(plain)).to include('Physical AS (Blunt)')
      expect(said.(plain)).not_to include('pAS')
      expect(lines.(plain)).to be_empty
      expect(suite.combat_state[:switches]).to eq('combat-head' => true, 'combat-stance' => true, 'combat-short' => false, 'combat-lines' => false)

      suite.combat_set('combat-short', true)
      short = draw.(1600, 110)
      expect(said.(short)).to include('pAS')
      expect(said.(short).grep(/Physical AS/)).to be_empty
      shorts = suite.combat_state[:items].map { |i| i[:short] }
      names = ->(l) { l.select { |ly| ly[:kind] == :label && shorts.include?(ly[:text]) }.map { |ly| ly[:x] }.uniq.size }
      expect(names.(draw.(700, 110))).to be > 700 / suite::COMBAT_SIDE_W # more columns than the long names get

      suite.combat_set('combat-lines', true)
      ruled = draw.(1600, 110)
      expect(lines.(ruled).select { |ly| ly[:w] == 1 }).not_to be_empty # one stat a column: a line between the columns
      tall = draw.(150, 600)
      expect(lines.(tall).select { |ly| ly[:h] == 1 }).not_to be_empty # one column: a line between the stats
      expect(tall.select { |ly| ly[:kind] != :region }).to all(satisfy { |ly| ly[:x] >= 0 && ly[:x] + ly[:w] <= 150 })
      tree = board_page
      expect(suite::COMBAT_SWITCHES.keys.map { |k| menu_item(tree, k.tr('-', '_')).props[:checked] }).to eq([true, true, true, true])
      suite.combat_set('combat-lines', false)
      expect(suite.combat_state[:switches]['combat-lines']).to be(false)
    end

    it 'leaves out REFRESH with the age of the reading, and the stance line, each by a switch that starts on' do
      draw = lambda do
        l = []
        suite.combat_layers(l, spec.art, suite.combat_state, 400, 300)
        l
      end
      said = ->(l) { l.select { |ly| ly[:kind] == :label }.map { |ly| ly[:text] } }
      first = ->(l) { l.select { |ly| ly[:kind] == :label && ly[:text] == 'Physical AS (Blunt)' }.map { |ly| ly[:y] }.min }
      all = draw.()
      expect(said.(all)).to include('REFRESH', 'Offensive: AS 100% / DS 0%')
      suite.combat_set('combat-stance', :flip)
      bare = draw.()
      expect(said.(bare)).to include('REFRESH')
      expect(said.(bare)).not_to include('Offensive: AS 100% / DS 0%')
      expect(bare.map { |ly| ly[:key] }).not_to include('tip_cs_stance')
      expect(first.(bare)).to eq(first.(all) - suite.row_px) # the stats move up into its line
      suite.combat_set('combat-head', false)
      none = draw.()
      expect(said.(none)).not_to include('REFRESH')
      expect(none.map { |ly| ly[:key] }).not_to include('combat_refresh')
      expect(first.(none)).to eq(2)
      expect(suite.combat_state[:switches].values_at('combat-head', 'combat-stance')).to eq([false, false])
      suite.combat_set('combat-stance', :flip)
      expect(said.(draw.())).to include('Offensive: AS 100% / DS 0%')
    end

    it 'gives each hotbar a switch for its own title, on at first, which a button being moved still shows' do
      spells = [{ num: 401, name: 'Elemental Defense I', kind: :ward, on: false, time: nil, cost: 1, type: 'defense' }]
      draw = lambda do |bar, look, more = {}|
        l = []
        st = { look: look }.merge(more)
        case bar
        when 'hotfav' then suite.hotfav_layers(l, spec.art, st.merge(buttons: spells.map { |s| suite.hot_spell_button(s) }), 300)
        when 'hotmagic' then suite.hotmagic_layers(l, spec.art, st.merge(groups: [{ id: '4', title: 'MINOR ELEMENTAL', spells: spells }]), 300)
        else suite.hotbar_layers(l, spec.art, st.merge(stances: %w[offensive defensive]), 300)
        end
        l
      end
      top = ->(l) { l.select { |ly| ly[:kind] == :region && ly[:activates] }.map { |ly| ly[:y1] }.min }
      suite::HOT_TITLES.each do |bar, title|
        expect(suite::HOT_LOOKS[bar]).to include(:title)
        expect(suite::DEFAULT_SETTINGS[suite::HOT_LOOKS[bar][:title]]).to be(true)
        on = draw.(bar, { title: true, captions: true })
        off = draw.(bar, { title: false, captions: true })
        expect(on.map { |ly| ly[:text] }).to include(title), bar
        expect(off.map { |ly| ly[:text] }).not_to include(title), bar
        expect(top.(on) - top.(off)).to eq(suite.title_px), bar # the buttons take its room
        moving = draw.(bar, { title: false, captions: true }, moving: { name: 'Kill', region: 'hot_kill' })
        expect(moving.map { |ly| ly[:text] }).to include('CLICK WHERE KILL GOES'), bar
      end
      suite.settings['hot-fav-title'] = true
      suite.hot_look_flip('hotfav', 'title')
      expect(suite.hot_look('hotfav')[:title]).to be(false)
    ensure
      suite.settings['hot-fav-title'] = true
    end

    it 'refuses a choice it does not know' do
      suite.combat_set('combat-show', 'sometimes')
      expect(suite.combat_state[:show]).to eq('both')
    end
  end

  describe 'the character manager (CHECK IN at an inn)' do
    let(:mgr) { LodeCharManager }

    after { mgr.instance_variable_set(:@open, false) }

    it 'is open from its title until you check back out or a room shows' do
      mgr.instance_variable_set(:@open, false)
      mgr.observe("GEMSTONE IV CHARACTER MANAGER SYSTEM\nCharacter: Adventurer\n     4. Done\nEnter selection and press enter:\n")
      expect(mgr.open?).to be(true)
      mgr.observe('<style id="roomName" /><style id=""/><compass></compass><prompt time="1">I&gt;</prompt>')
      mgr.observe('That is not a valid skill number.')
      expect(mgr.open?).to be(true)
      mgr.observe('Leaving your room, you check back out of the Raging Thrak Inn, wander over to the front desk.')
      expect(mgr.open?).to be(false)
      mgr.observe('GEMSTONE IV CHARACTER MANAGER SYSTEM')
      mgr.observe("[Raging Thrak Inn, Front Desk]\nObvious exits: north")
      expect(mgr.open?).to be(false)
    end

    it 'opens only for the title on a line of its own, not for a player who says it' do
      stub_const('DownstreamHook', Class.new { def self.add(*) = nil; def self.remove(*) = nil })
      mgr.instance_variable_set(:@open, false)
      mgr.observe(%(<preset id='speech'>Mallory says</preset>, "GEMSTONE IV CHARACTER MANAGER SYSTEM"))
      mgr.observe('Mallory traces GEMSTONE IV CHARACTER MANAGER SYSTEM in the dirt.')
      expect(mgr.open?).to be(false)
      mgr.start(['Mallory says, "GEMSTONE IV CHARACTER MANAGER SYSTEM"'])
      expect(mgr.open?).to be(false)
      mgr.observe("<output class=\"mono\"/>\nGEMSTONE IV CHARACTER MANAGER SYSTEM\nCharacter: Adventurer\n")
      expect(mgr.open?).to be(true)
    ensure
      mgr.stop
    end

    it 'holds the AS/CS/DS/TD reading while it is open' do
      mgr.instance_variable_set(:@open, true)
      allow(suite).to receive(:combat_shown?).and_return(true)
      expect(LodeCombatStats).not_to receive(:tick)
      suite.combat_tick
    end
  end

  describe 'the bars drawn as art' do
    let(:suite) { LodeSpec.suite }
    let(:src) { { pics: '/pics/', prefix: '/art/' } }
    let(:model) do
      { health: [214, 315], mana: [0, 264], stamina: [228, 228], spirit: [1, 12], stance_value: 20, stance_text: 'advance', enc_value: 0, enc_text: 'None',
        fxp: [1412, 1471], resources: [41_500, 138_400], resource_type: "Nature's Grace", profession: 'Ranger' }
    end

    after { %i[lode_status lode_mono].each { |k| Thread.current[k] = nil } }

    def drawn(mod = {}) = suite.l6_part_layers('bars', model.merge(mod), src, 306, 66, bar_rows: [4, false])
    def pictures(layers) = layers.select { |l| l[:kind] == :image }.map { |l| l[:src] }

    it 'has every picture a bar can ask for' do
      frames = %w[health mana stamina spirit stance stance_mid stance_open burden mind weekly total paladin].concat(suite::BAR_RESOURCES.values).uniq.map { |k| "frame_#{k}" }
      fills = suite::BAR_LIGHT.keys.map { |k| "fill_#{k}" }
      expect(suite::Pictures.names('bars').keys).to include(*frames, *fills, 'tail', 'edge', 'rim', 'chip_on', 'chip_off')
      suite::BAR_RESOURCES.each_key do |type|
        frame, fill = suite.bar_look(:resource, type.upcase, { resource_type: type })
        expect(frames).to include("frame_#{frame}"), type
        expect(suite::BAR_LIGHT[fill]).to be_truthy, type
      end
    end

    it 'draws a frame and a fill for each bar, no fill on an empty one' do
      pics = pictures(drawn)
      expect(pics.grep(/frame_/).size).to eq(9)
      expect(pics).to include('/pics/bars/frame_stance_open.png', '/pics/bars/fill_ranger.png', '/pics/bars/fill_spirit.png')
      expect(pics).not_to include('/pics/bars/fill_mana.png')
    end

    it "gives Devotion the paladin's bar for a paladin, and an unknown resource a plain one" do
      look = ->(type, prof) { suite.bar_look(:resource, type.upcase, { resource_type: type, profession: prof }).first }
      expect([look.('Devotion', 'Cleric'), look.('Devotion', 'Paladin'), look.('Something new', 'Bard')]).to eq(%w[cleric paladin total])
    end

    it 'shows the values alone, inside their bars, and says in the tip which bar it is' do
      [*suite::BAR_RESOURCES.keys, 'Something quite new', ''].each do |type|
        layers = drawn(resource_type: type, stance_text: 'defensive', fxp: [1471, 1471])
        labels = layers.select { |l| l[:kind] == :label }
        expect(labels.map { |l| l[:text] }.uniq).to match_array(%w[214/315 0/264 228/228 1/12 defensive None 1,471/1,471 41.5k 138k])
        bars = layers.select { |l| l[:src].to_s.include?('/frame_') }
        values = labels.select { |l| l[:foreground] == suite::VALUE }
        bars.zip(values).each do |bar, value|
          expect(value[:x]).to be >= bar[:x] + suite::BAR_FILL_X[0] + 2, "#{type} #{value[:text]}"
          expect(value[:x] + value[:w]).to be <= bar[:x] + suite::BAR_FILL_X[1]
        end
        tips = layers.select { |l| l[:kind] == :region }.map { |l| l[:label] }
        expect(tips).to include('Health: 214/315', 'Mana: 0/264', 'Stamina: 228/228', 'Spirit: 1/12', 'Stance: defensive', 'Encumbrance: None')
        expect(tips.size).to eq(9)
      end
    end

    it 'edges the values as thickly above as below, over a dimmed fill' do
      layers = drawn(fxp: [1471, 1471])
      shades = [suite::BAR_SHADE, suite::BAR_SHADE_PALE]
      fills = layers.each_index.select { |i| layers[i][:src].to_s.include?('/fill_') }
      expect(fills).not_to be_empty
      expect(fills.map { |i| layers[i + 1][:color] }).to all(satisfy { |c| shades.include?(c) })
      layers.each_index.select { |i| layers[i][:foreground] == suite::VALUE }.each do |i|
        middle = ->(l) { l[:y] + (l[:h] / 2.0) }
        off = layers[i - 4, 4].map { |l| middle.(l) - middle.(layers[i]) }
        expect(off.min).to eq(-off.max)
        expect(off.max).to be >= 1
      end
    end

    it 'keeps one text size through every stance, and as the pools empty and the mind fills' do
      base = { health: [315, 315], mana: [264, 264], stamina: [228, 228], spirit: [12, 12], stance_value: 100, stance_text: 'defensive', enc_value: 0,
               enc_text: 'None', fxp: [0, 1471], mind_text: 'clear', resources: [50_000, 138_400], resource_type: 'Vitality' }
      size = ->(m) { suite.vital_bar_rows(base.merge(m), spec.art.merge(pics: '/pics/')).last }
      states = %w[offensive advance forward neutral guarded defensive].map { |t| { stance_text: t, stance_value: 40 } } +
               [{ stamina: [9, 228], mana: [0, 264] }, { fxp: [1471, 1471] }]
      expect(states.map(&size).uniq).to eq([size.({})])
    end

    it 'uses the gray pictures in grayscale, and the plain bars in text mode' do
      Thread.current[:lode_mono] = true
      expect(pictures(drawn)).to all(start_with('/art/gray_bars1/'))
      Thread.current[:lode_mono] = nil
      Thread.current[:lode_status] = 'text'
      expect(pictures(drawn).grep(/bars/)).to be_empty
      expect(drawn.map { |l| l[:text] }.compact.join(' ')).to include('HEALTH')
    end

    describe 'each on or off' do
      let(:kinds) { %i[health mana stamina spirit stance burden mind weekly total] }
      let(:chips) { [[:lum, 'LUM', false, 'Gift of Lumnis'], [:fash, 'FASH', false, 'Tutelage'], [:rpa, 'RPA', true, 'RPA: active'], [:scroll, '50%', true, 'Scroll']] }

      around do |example|
        was = suite::BAR_SHOWS.values.to_h { |key, _| [key, suite.settings[key]] }
        example.run
      ensure
        suite.settings.merge!(was)
      end

      before { allow(suite).to receive(:save_settings) }

      # The part as the page draws it: at the size and in the rows it works out.
      def fitted(off = [], width = 160, height = 200, **mod)
        m = model.merge(bonuses: chips.reject { |key,| off.include?(key) }, bars_off: off).merge(mod)
        zoom, *rows = suite.l6_bars_fit(m, width, height)
        [suite.l6_part_layers('bars', m, src, (width / zoom).floor, (height / zoom).floor, bar_rows: rows), zoom]
      end

      def said(layers) = layers.select { |l| l[:kind] == :region }.map { |l| l[:label][/\A[\w%]+/] }

      it 'has a switch for each, which the menu and SETTINGS set' do
        expect(suite.bars_off).to be_empty
        suite::BAR_SHOWS.each do |what, (key, _)|
          suite.dialog_handle([:dialog, :bar_show, what, false])
          expect(suite.settings[key]).to be(false), what
          expect(suite.bars_off).to eq([what.to_sym])
          expect(suite.part_resets).to include('bars')
          suite.dialog_handle([:dialog, :bar_show, what, true])
          expect(suite.bars_off).to be_empty
        end
        suite.dialog_handle([:dialog, :bar_show, 'font-scale', false]) # nothing else is set by it
        expect(suite.settings['font-scale']).not_to be(false)
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*suite::BAR_SHOWS.values.map(&:first))
        allow(suite).to receive(:msg)
        suite.dialog_handle([:dialog, :bar_show, 'mana', false])
        suite.part_reset('bars')
        expect(suite.settings['bar-mana']).to be(true)
      end

      it 'leaves out the ones that are off, and no gap where they were' do
        all = %w[Health Mana Stamina Spirit Stance Encumbrance Mind Resource Nature Gift Tutelage RPA Scroll]
        expect(said(fitted[0])).to match_array(all)
        { health: 'Health', mana: 'Mana', stamina: 'Stamina', spirit: 'Spirit', stance: 'Stance', burden: 'Encumbrance', mind: 'Mind', weekly: 'Resource', total: 'Nature',
          lum: 'Gift', fash: 'Tutelage', rpa: 'RPA', scroll: 'Scroll' }.each do |what, name|
          layers, = fitted([what])
          expect(said(layers)).to match_array(all - [name]), what.to_s
          tops = layers.select { |l| l[:key].to_s.start_with?('bar_', 'bonus_') }.map { |l| l[:y1] }.uniq.sort
          expect(tops.first).to be <= 3
          expect(tops.each_cons(2).map { |a, b| b - a }.max).to be <= suite::L6_BAR_CELL[1] + 2, what.to_s
        end
      end

      it 'has the room of the chips and the resources too when those are off' do
        expect(fitted([], 160, 100, bonuses: nil, resources: nil)[1]).to be > fitted([], 160, 100, resources: nil)[1]
        layers, = fitted([], 160, 200, bonuses: nil, resources: nil)
        expect(said(layers)).to eq(%w[Health Mana Stamina Spirit Stance Encumbrance Mind])
        layers, = fitted([:mind], 160, 200, resources: nil)
        expect(said(layers).last(4)).to eq(%w[Gift Tutelage RPA Scroll])
      end

      it 'keeps MIND with the chips, and the two resources, each in one column' do
        m = model.merge(bonuses: chips)
        expect(suite.l6_bar_shape(m)).to eq(lead: 6, mind: 1, rest: 2, chips: 4)
        expect(suite.l6_bar_shape(m.merge(bars_off: %i[mind mana]))).to eq(lead: 5, mind: 0, rest: 2, chips: 4)
        column = ->(shape, per, *items) { suite.l6_bar_slots(shape, per)[0].values_at(*items).map(&:first).uniq.size }
        expect(column.({ lead: 6, mind: 1, rest: 2, chips: 4 }, 7, 6, :chips)).to eq(1)
        expect(column.({ lead: 4, mind: 1, rest: 2, chips: 4 }, 5, 4, :chips)).to eq(1)
        expect(column.({ lead: 4, mind: 0, rest: 2, chips: 0 }, 5, 4, 5)).to eq(1)
        # Nine bars and both rows of chips, all in one column.
        expect(suite.l6_bars_fit(m, 100, 400)[1, 2]).to eq([11, true])
        expect(suite.l6_bars_fit(m.merge(bonuses: chips.first(2)), 100, 400)[1, 2]).to eq([10, false]) # two fit on one
      end

      it 'draws any choice of them in any size' do
        [[], [:lum], %i[lum rpa], %i[fash rpa scroll], %i[lum fash rpa scroll], *kinds.map { |k| [k] }, *kinds.map { |k| kinds - [k] }, kinds].each do |off|
          [{}, { bonuses: nil }, { resources: nil }, { bonuses: nil, resources: nil }].each do |mod|
            [[80, 20], [160, 200], [900, 24], [300, 66]].each do |w, h|
              layers, = fitted(off, w, h, **mod)
              places = layers.select { |l| l[:kind] == :region }.map { |l| l.values_at(:x1, :y1) }
              expect(places.uniq.size).to eq(places.size)
              expect(places.size).to eq([(kinds - off - (mod.key?(:resources) ? %i[weekly total] : [])).size + (mod.key?(:bonuses) ? 0 : (chips.map(&:first) - off).size), 1].max)
            end
          end
        end
      end

      it 'says how to have them back when every one is off' do
        off = %i[health mana stamina spirit stance burden mind]
        layers, = fitted(off, 160, 200, bonuses: nil, resources: nil)
        expect(layers.find { |l| l[:kind] == :label }[:text]).to start_with('Every bar')
        expect(layers.find { |l| l[:kind] == :region }[:label]).to include('Right-click BARS')
        gone = model.merge(bars_off: off, resources: nil)
        expect(suite.simple_bars(gone).map(&:last).join).to include('Every bar is off')
        some = suite.simple_bars(model.merge(bars_off: %i[mana])).map(&:last).join(' ')
        expect(some).to include('Health')
        expect(some).not_to include('Mana')
      end

      it 'takes the two older switches as all of theirs, from a file or a command' do
        suite.settings['display-bonuses'] = false # as an imported file of 1.0.0 leaves it
        suite.save_settings
        expect(suite.split_bar_groups(suite.settings)).to include('display-bonuses' => true, 'bar-lum' => false, 'bar-scroll' => false, 'bar-weekly' => true)
        expect(suite.bars_off).to eq(%i[lum fash rpa scroll])
        expect(suite.bar_group_on?('display-bonuses')).to be(false)
        expect(suite.bar_group_on?('display-resources')).to be(true)
        allow(suite).to receive(:msg)
        suite.apply_flags(['--display-bonuses=on', '--display-resources=off'])
        expect(suite.bars_off).to eq(%i[weekly total])
        suite.apply_flags(['--display-resources=on'])
        expect(suite.bars_off).to be_empty
        expect(suite.setup_main_fields.map { |f| f[:key] }).to include('bar-lum', 'bar-health').and(satisfy { |keys| (keys & suite::BAR_GROUPS.keys).empty? })
      end

      it 'takes them on and off from a file of 1.0.0, and a file of now as it is' do
        allow(suite).to receive_messages(msg: nil, story_repaint: nil)
        read = lambda do |prefs, merge|
          suite.transfer_apply({ kind: 'lode', cats: { 'prefs' => suite.transfer_clean('prefs', prefs) } }, ['prefs'], merge: merge)
          suite.bars_off
        end
        both = suite::BAR_GROUPS.keys
        six = %i[weekly total lum fash rpa scroll]
        [true, false].each do |merge|
          expect(read.(both.to_h { |k| [k, false] }, merge)).to eq(six)
          expect(read.({ 'display-resources' => true }, merge)).to eq(six - %i[weekly total])
          expect(read.({ 'display-bonuses' => true }, merge)).to be_empty
          suite.settings.merge!('bar-lum' => false, 'bar-total' => false)
          now = suite.transfer_collect(['prefs'])['prefs']
          expect(read.(both.to_h { |k| [k, false] }, merge)).to eq(six)
          expect(read.(now, merge)).to eq(%i[total lum])
          expect(read.({ 'links' => true }, merge)).to eq(%i[total lum]) # one that says nothing of them
          suite.settings.merge!('bar-lum' => true, 'bar-total' => true)
        end
      end

      it 'leaves your bars in BATTLE alone' do
        m = model.merge(bars_off: %i[health mana], battle: { list: [], hits: {}, names: true, health: 'numbers', bars: 100 })
        mine = suite.l6_part_layers('battle', m, src, 800, 200).select { |l| l[:key].to_s.start_with?('mine_') }
        expect(mine.size).to eq(7)
      end
    end

    it 'is a page the WebUI takes' do
      layers = drawn
      expect { Lich::WebUI::Contract::COMPOSITE_LAYER }.not_to raise_error
      expect(layers.select { |l| l[:kind] == :image }.flat_map { |l| l.values_at(:x, :y, :w, :h) }).to all(be_an(Integer))
      expect(layers.size).to be < 256
    end
  end

  describe 'the ROUNDTIME part' do
    let(:end_ms) { 1_900_000_000_000 }

    def clock(total, ends) = { clock: true, total: total, start_ms: ends - (total * 1000), end_ms: ends }

    def rt_layers(rt, width = 170, height = 84)
      suite.l6_part_layers('rt', { rt: { layout: 'auto', cast_on: true }.merge(rt) }, spec.art, width, height)
    end

    # The part alone in a composite, validated as a refresh validates it.
    def validate(layers)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'rt', title: 'RT', root_props: { bare: true })
      tb.composite(key: 'rt', width: 170, height: 84, layers: layers)
      tb.build
    end

    after { suite.instance_variable_set(:@rt_clock, nil) }

    it 'steps its rings and seconds where the WebUI has no time-driven layers' do
      suite.instance_variable_set(:@rt_clock, false)
      gauge = { secs: 3, total: 5, step: (3 / 5.0 * suite::RtArt::DIAL_STEPS).ceil }
      layers = rt_layers(style: 'dial', hard: gauge, cast: { secs: 0, step: 0, total: 0 })
      expect(layers.select { |l| l[:kind] == :label }.map { |l| l[:text] }).to include('3')
      expect(layers.none? { |l| l.key?(:sweep) || l.key?(:countdown) || l.key?(:shown_until) }).to be(true)
      expect { validate(layers) }.not_to raise_error
    end

    it 'hands the countdown to the browser clock in every look' do
      rt = { hard: clock(5, end_ms), cast: clock(10, end_ms + 3000) }
      suite::RT_STYLES.each do |style|
        layers = rt_layers(rt.merge(style: style))
        counts = layers.select { |l| l[:countdown] }
        expect(counts.map { |l| l[:countdown] }).to eq([{ end: end_ms }, { end: end_ms + 3000 }]), style
        # Each drawn layer has its time: the running look until the end, the
        # idle look from it, and a block or sand frame inside that window.
        drawn = layers.select { |l| %i[image label bar].include?(l[:kind]) }
        expect(drawn.all? { |l| l[:shown_until] || l[:shown_from] }).to be(true), style
        expect(drawn.all? { |l| !(l[:shown_until] && l[:shown_from]) || l[:shown_from] < l[:shown_until] }).to be(true), style
        expect(drawn.select { |l| l[:shown_from] && !l[:shown_until] }.map { |l| l[:shown_from] }.uniq).to eq([end_ms, end_ms + 3000]), style
      end
      ring = rt_layers(rt.merge(style: 'dial')).select { |l| l[:sweep] }
      expect(ring.map { |l| l[:sweep] }).to eq([{ start: end_ms - 5000, end: end_ms }, { start: end_ms - 7000, end: end_ms + 3000 }])
    end

    it 'centers each hourglass in its ring' do
      # where the hourglass's own middle is in its 96-pixel picture
      middles = { hard: 48.0, cast: 47.5 }
      idle = { secs: 0, step: 0, total: 0 }
      middles.each do |kind, middle|
        layers = []
        suite.rt_ring(layers, spec.art, kind, 'RT', idle, 0, 0, 170, 170)
        ring, glass = layers.select { |l| l[:kind] == :image }
        center = glass[:x] + (glass[:w] * middle / 96)
        expect(center).to be_within(1).of(ring[:x] + (ring[:w] / 2.0)), kind.to_s
        expect(glass[:x] + glass[:w]).to be <= ring[:x] + ring[:w]
      end
    end

    it 'holds the gauge still for the whole roundtime, so the page is not redrawn as it counts' do
      allow(suite).to receive(:rt_clock?).and_return(true)
      offset = 0.0
      stub_const("XMLData", Module.new)
      XMLData.define_singleton_method(:server_time_offset) { offset }
      suite.instance_variable_set(:@rt_seen, nil)
      ends = Time.now.to_f + 4.6
      first = suite.rt_gauge(:hard, ends)
      expect(first).to include(clock: true, total: 5)
      offset = 0.3
      expect(suite.rt_gauge(:hard, ends)).to eq(first)
      offset = -5.0
      expect(suite.rt_gauge(:hard, ends)).to eq(secs: 0, step: 0, total: 5)
    end

    describe 'on the simple page' do
      def heard(view, look = 'text')
        model = spec.busy_model(l6: view, design: 'l6', simple: true, simple_open: ['rt'], rt: suite.rt_state(view), icons: look)
        spec.build(model).each.flat_map { |node| node.props[:content].to_s.lines(chomp: true) }.grep(/round ?time.*(left|now)/i)
      end

      it 'says one time for each, at the start, on the way and after, behind another tab or not' do
        was = suite.settings.dup
        start = Time.at(1_900_000_000)
        stub_const('XMLData', double(roundtime_end: start.to_i + 8, cast_roundtime_end: start.to_i + 3, server_time_offset: 0))
        hard, cast = suite::RT_KINDS.map(&:last)
        says = ->(name, secs) { "#{name}: #{secs.zero? ? 'none now' : "#{secs} second#{'s' if secs != 1} left"}" }
        [true, false].product(%w[room rt], %w[text icons], [true, false]).each do |clock, front, look, cast_on|
          allow(suite).to receive(:rt_clock?).and_return(clock)
          suite.instance_variable_set(:@rt_seen, nil)
          suite.settings.merge!('design' => 'l6', 'simple-page' => true, 'simple-open' => ['rt'], 'rt-cast' => cast_on,
                                'l6' => { 'rt' => [0, 0, 240, 110, true], 'room' => [0, 0, 240, 110, true], 'tabs' => [{ 'ids' => %w[room rt], 'host' => 'room', 'on' => front }] })
          view = suite.l6_view
          [0, 1, 2, 3, 5, 7, 8, 20].each do |passed|
            allow(Time).to receive(:now).and_return(start + passed)
            want = [says.(hard, [8 - passed, 0].max)]
            want << says.(cast, [3 - passed, 0].max) if cast_on
            expect(heard(view, look)).to eq(want), "#{[clock, front, look, cast_on, passed]}"
          end
        end
      ensure
        suite.settings.replace(was)
        suite.instance_variable_set(:@rt_seen, nil)
        suite.apply_icon_sizes({})
      end

      it 'is drawn again as each second goes, which the drawing never is' do
        start = Time.at(1_900_000_000)
        stub_const('XMLData', double(roundtime_end: start.to_i + 8, cast_roundtime_end: 0, server_time_offset: 0))
        allow(suite).to receive_messages(rt_clock?: true, part_read?: true)
        states = lambda do |simple|
          allow(suite).to receive(:simple?).and_return(simple)
          suite.instance_variable_set(:@rt_seen, nil)
          [0, 0.4, 1, 2].map { |passed| allow(Time).to receive(:now).and_return(start + passed); suite.rt_state({}) }
        end
        expect(states.(false).uniq.size).to eq(1)
        expect(states.(true).map { |state| state[:left] }).to eq([[8, 0], [8, 0], [7, 0], [6, 0]])
      ensure
        suite.instance_variable_set(:@rt_seen, nil)
      end
    end

    it 'validates its time-driven layers where the WebUI has them' do
      skip 'this lich-5 checkout has no time-driven composite layers' unless suite.rt_clock?

      rt = { hard: clock(5, end_ms), cast: clock(10, end_ms + 3000) }
      suite::RT_STYLES.each do |style|
        expect { validate(rt_layers(rt.merge(style: style))) }.not_to raise_error, style
      end
    end

    it 'never draws text larger than the WebUI takes, however large a part is' do
      model = spec.busy_model(l6: suite.l6_view, styles: suite.style_view, dialog: suite.dialog_view)
      layers = suite.l6_part_layers('rt', model, spec.art, 1600, 1000)
      expect(layers.select { |x| x[:kind] == :label }.map { |x| x[:font_size] }.max).to be <= suite::LABEL_PX[1]
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1700, 1100] })
      tb.instance_exec { composite(key: 'rt', width: 1600, height: 1000, scale: 1.0, clip_layers: true, layers: layers) }
      expect { tb.build }.not_to raise_error # a page with larger text is refused, and the window freezes
    end
  end

  describe 'buff and debuff rings' do
    let(:end_ms) { 1_900_000_000_000 }
    let(:timed) do
      { name: 'Bleeding', icon: 'drop.debuff', color: :debuff, time: ' ', tip: 'Bleeding: ends at 1:00:00 PM',
        clock: { start_ms: end_ms - 20_000, end_ms: end_ms } }
    end
    let(:posture) { { name: 'Sitting', icon: 'chair.posture', color: :posture, time: '', tip: 'Sitting' } }

    after { suite.instance_variable_set(:@fx_clock, nil) }

    it 'turns the ring and counts the time by the browser clock' do
      layers = []
      suite.effects_icons(layers, spec.art, 0, 1, [timed, posture], 'fx', 'none', 300, nil, nil, 'buffs')
      ring = layers.find { |l| l[:sweep] }
      expect(ring[:sweep]).to eq(start: end_ms - 20_000, end: end_ms)
      expect(ring[:src]).to end_with(suite::Icons.ring_name(suite::Icons::RING_STEPS))
      expect(layers.count { |l| l[:kind] == :image && l[:src].end_with?(suite::Icons.ring_name(0)) }).to eq(1)
      expect(layers.select { |l| l[:countdown] }.map { |l| l[:countdown] }).to eq([{ end: end_ms, format: 'compact' }])
      text = []
      suite.effects_text(text, 0, 60, [timed, posture], 'fx', 'none', 300, nil, nil)
      expect(text.select { |l| l[:countdown] }.map { |l| l[:countdown] }).to eq([{ end: end_ms, format: 'compact' }])
    end

    it 'keeps the stepped ring and time where the WebUI cannot count compact times' do
      stepped = timed.except(:clock).merge(ring: 12, time: '10s')
      layers = []
      suite.effects_icons(layers, spec.art, 0, 1, [stepped], 'fx', 'none', 300, nil, nil, 'buffs')
      expect(layers.none? { |l| l[:sweep] || l[:countdown] }).to be(true)
      expect(layers.map { |l| l[:text] }).to include('10s')
    end

    it 'validates where the WebUI has the compact countdown' do
      skip 'this lich-5 checkout has no compact countdown' unless suite.fx_clock?

      %w[icons emoji text].each do |mode|
        model = spec.busy_model(icons: mode)
        model[:suite][:effects] = [timed, posture]
        expect { spec.build(model) }.not_to raise_error, mode
      end
    end
  end

  describe 'Tab in the command line' do
    let(:settings) { suite.settings }

    after { settings.delete('tab-target') }

    def tab(map) = map.find { |k| k[:code] == 'Tab' && k[:state].zero? }

    it 'is handed over while the command line has the focus, unless switched off' do
      expect(tab(suite.macro_keymap(recall: true))).to eq(code: 'Tab', state: 0, in_text: true)
      expect(tab(suite.macro_keymap(recall: false))).to be_nil
      settings['tab-target'] = false
      expect(tab(suite.macro_keymap(recall: true))).to be_nil
    end

    it 'sends TARGET NEXT, and Shift+Tab is left to move the focus' do
      expect(suite).to receive(:macro_send).with('target next').once
      suite.macro_pressed('Tab', 0)
      suite.macro_pressed('Tab', 1)
    end
  end

  describe 'SETTINGS and the dialogs' do
    let(:settings) { suite.settings }

    before do
      allow(suite).to receive(:msg)
      allow(suite).to receive(:voice_names).and_return([])
    end

    after do
      suite.dialog_close
      %w[dialog-geo rt-style rt-layout story-times story-buffer creature-icons background on-top].each { |k| settings.delete(k) }
    end

    # The dialog as the page draws it, through the real builder.
    def dialog_tree(page_w = 1400)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
      tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, Queue.new, LodeSpec.suite.dialog_view, 1.0, page_w, 900, page_w) }
      tb.build.each.to_h { |c| [c.props[:key].to_s, c] }
    end

    def box(tree, kind) = tree.find { |k, _| k.start_with?("dlg_#{kind}_") }.last

    it 'has a tab for the whole window and for each part, each option once' do
      suite.dialog_open('settings')
      v = suite.dialog_view
      names = v[:sections].map { |s| s[:name] }
      expect(names.first).to eq('Frontend')
      expect(names).to include('Story', 'Command line', 'Bars', 'Doll', 'Creatures', 'Roundtime', 'AS/CS/DS/TD', 'Map', 'Screen reader')
      keys = suite.settings_section_fields(v[:sections]).map { |f| f[:key] }
      expect(keys).to eq(keys.uniq)
      expect(keys).to include('design', 'font-scale', 'links', 'story-times', 'rt-style', 'combat-order', 'quick-look', 'reader-rate')
      expect(keys).not_to include('display-silver', 'display-bounty', 'display-room', 'display-atp', 'display-tp', 'display-percentcap')
      whole = v[:sections].first
      expect(suite.settings_section_fields([whole]).map { |f| f[:key] }.grep(/\Astory-/)).to be_empty
      expect(dialog_tree["dlg_stabs_#{v[:rev]}_0"].props[:vertical]).to be(true)
    end

    it 'offers message formatting and the familiar speech copy as two choices' do
      suite.dialog_open('settings')
      feeds = suite.dialog_view[:sections].find { |s| s[:name] == 'Communication' }
      expect(suite.settings_section_fields([feeds]).map { |f| f[:key] }).to include('messaging', 'familiar-speech')
      expect(suite::SETTINGS_AT_START).to include('messaging', 'familiar-speech')
    end

    it 'hooks the stream only for what is switched on' do
      hooks = {}
      hook_class = Class.new do
        define_singleton_method(:add) { |name, action, **_how| hooks[name] = action }
        define_singleton_method(:remove) { |name| hooks.delete(name) }
      end
      stub_const('DownstreamHook', hook_class)
      messaging = ::LodeMessaging
      line = "Arlen just bit the dust!\n"
      allow(messaging).to receive(:messaging_transform).and_return('marked')
      allow(messaging).to receive(:messaging_frontend_text) { |text| text }

      messaging.start(mark_messages: false, familiar_speech: false)
      expect(hooks).to be_empty
      messaging.start(mark_messages: true, familiar_speech: false)
      expect(hooks.values.first.call(line)).to eq('marked')
      stub_const('LodeMessaging::MESSAGING_SAGA_FRONTEND', true)
      messaging.start(mark_messages: false, familiar_speech: true)
      expect(hooks.values.first.call(line)).to eq(line)
    ensure
      messaging&.stop
    end

    it 'keeps each value as its field takes it on Okay' do
      suite.dialog_open('settings')
      suite.dialog_handle([:dialog, :ok, { 'rt-style' => 'blocks', 'rt-layout' => 'sideways', 'story-times' => true,
                                           'story-buffer' => 999_999, 'creature-icons' => 30.4, 'background' => 'nonsense' }])
      expect(settings['rt-style']).to eq('blocks')
      expect(settings['rt-layout']).not_to eq('sideways')
      expect(settings['story-times']).to be(true)
      expect(settings['story-buffer']).to eq(suite::STORY_KEEP_RANGE.last)
      expect(settings['creature-icons']).to eq(30)
      expect(settings['background']).not_to eq('nonsense')
      expect(suite.dialog_view).to be_nil
    end

    it 'takes the sound file picked with Browse..., and the page still draws with it' do
      Dir.mktmpdir do |dir|
        queue = Queue.new
        suite.instance_variable_set(:@story_events, queue)
        allow(suite).to receive(:sound_play)
        pick = lambda do |path|
          allow(suite).to receive(:pick_command).and_return([RbConfig.ruby, '-e', '$stdout.binmode; print ARGV[0]', path])
          suite.dialog_handle([:dialog, :alert_browse, 'announce'])
          suite.instance_variable_get(:@pick_thread).join(20)
          suite.dialog_handle(queue.pop(true)) unless queue.empty?
          expect { dialog_tree }.not_to raise_error
          suite.dialog_view
        end
        suite.dialog_open('settings')
        ext = suite.alert_types.first
        good = File.join(dir, "it's a [long] & odd name #{'x' * 90}#{ext}")
        File.binwrite(good, 'x')
        pick.(good)
        expect(suite.instance_variable_get(:@dialog)[:draft]['values']['alert-announce-sound']).to eq(good)
        other = File.join(dir, 'notes.txt')
        File.binwrite(other, 'x')
        [other, File.join(dir, "gone#{ext}"), ''].each { |path| pick.(path) } # no sound, not there, cancelled
        expect(suite.instance_variable_get(:@dialog)[:draft]['values']['alert-announce-sound']).to eq(good)
      end
    end

    it 'moves a dialog by its title and grows it by its corner, and remembers both' do
      suite.dialog_open('settings')
      x0, y0 = box(dialog_tree, 'settings').placement.values_at(:x, :y)
      suite.l6_handle([:l6, :press, 'dlg', :dlg_move, 500, 40, 1.0, 0, 0, 1])
      expect(suite.l6_handle([:l6, :release, 580, 90])).to eq(:dialog)
      expect(box(dialog_tree, 'settings').placement.values_at(:x, :y)).to eq([x0 + 80, y0 + 50])
      suite.l6_handle([:l6, :press, 'dlg', :dlg_size, 900, 600, 1.0, 0, 0, 1])
      suite.l6_handle([:l6, :release, 1000, 800])
      tree = dialog_tree
      expect(box(tree, 'settings').props[:width]).to eq(suite::DIALOG_W + 100)
      tabs_h = [suite::SETTINGS_SCROLL_H, (suite.dialog_view[:sections].size * suite::SETTINGS_TAB_H).round].max
      expect(tree['dlg_ss_frontend'].props[:height]).to eq(tabs_h + 200)
      suite.dialog_close
      suite.dialog_open('settings')
      expect(suite.dialog_view[:geo]).to include(w: suite::DIALOG_W + 100, grow: 200)
      suite.l6_handle([:l6, :press, 'dlg', :dlg_move, 500, 40, 1.0, 0, 0, 2])
      expect(suite.dialog_view[:geo]).to be_nil
    end

    it 'builds every dialog moved and grown' do
      settings['dialog-geo'] = suite::DIALOG_TITLES.keys.to_h { |k| [k, { 'x' => 10, 'y' => 10, 'w' => 900, 'grow' => 300 }] }
      allow(suite).to receive(:loot_seen_view).and_return(rows: [['A cave troll yawns.', 7], ['A cave troll nods.', 2]], total: 2, out: 1, on: true, combat: true)
      (suite::DIALOG_TITLES.keys - ['training']).each do |kind|
        suite.dialog_close
        suite.dialog_open(kind)
        tree = dialog_tree
        expect(tree).to include('dlg_move', 'dlg_size')
        expect(box(tree, kind).props[:width]).to eq(900), kind
        # Taller too: its list or box by the 300 pixels, or blank room above the buttons.
        tall = tree.values.any? { |c| c.type.to_s == 'scroll' && c.props[:height].to_i >= 300 }
        expect(tall || tree['dlg_spacer']&.props&.dig(:height) == 300).to be(true), kind
        next unless kind == 'repeated'

        expect(tree.keys).to include('dlg_rep_line', 'dlg_rep_all', 'dlg_rep_word_go').and(satisfy { |keys| keys.any? { |k| k.start_with?('dlg_rep_t_') } })
        expect(tree).not_to include('dlg_ok')
      end
    end

    describe 'the Training list' do
      let(:abilities) do
        suite.training_rows(["  Agility                   agility         0/40  Passive        Common          Stat",
                             "  Arcane Symbols            arcanesymbols   0/50  Passive        Common          Skill",
                             "  Arcane Scribe             arcanescribe    0/50  Passive        Elite           Artificer",
                             "  Arcane Archer             arcanearcher    0/3   Passive        Elite           Arcane Archer",
                             "  Transcend Destiny         trandest        4/10  Passive        Elite           Other",
                             "  Something New             somethingnew    0/5   Passive        Elite           Other"])
      end

      before do
        suite.training_data['ascension'] = { 'state' => :ready, 'rows' => abilities, 'points' => 60, 'at' => suite.l6_now }
        suite.dialog_open('training')
        suite.dialog_handle([:dialog, :tab, suite::TRAINING_SYSTEMS.index { |v, _| v == 'ascension' }])
        suite.dialog_handle([:dialog, :tr, :clear])
      end

      after { suite.training_data.delete('ascension') }

      def row(name) = suite.dialog_view[:tr][:rows].find { |r| r[:name] == name }

      def click(region)
        q = Queue.new
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
        tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, q, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
        drawn = tb.build.each.find { |c| c.props[:layers].to_a.any? { |l| l[:key].to_s == region } } or raise "no #{region}"
        tb.bindings.find { |(cid, event), _| cid == drawn.cid && event.to_s == 'surface_activate' }.last
          .call(Struct.new(:payload).new({ region: region, x: 0, y: 0, button: 'primary' }))
        suite.dialog_handle(q.pop) until q.empty?
      end

      it 'prices Elite abilities, Transcend Destiny among them' do
        costs = (1..10).map { |k| suite.training_cost('ascension', abilities[4], k) }
        expect(costs).to eq([10, 20, 30, 40, 50, 50, 50, 50, 50, 50])
        expect([5, 6, 50].map { |k| suite.training_cost('ascension', abilities[2], k) }).to eq([1, 2, 10])
        expect(suite.training_cost('ascension', abilities[3], 3)).to eq(15)
        expect(suite.training_cost('ascension', abilities[0], 11)).to eq(3)
        expect(suite.training_cost('ascension', abilities[5], 1)).to be_nil # not listed: the game says
        expect(row('Transcend Destiny')).to include(cost: '50', total: '100')
        expect(row('Agility')).to include(cost: '1', total: '0')
      end

      it 'adds 1 and 10 ranks from the row, never past the most, and picks the row' do
        3.times { click('add1_0') }
        click('add10_0')
        expect(row('Agility')).to include(goal: '13', cost: '3', total: '24', sel: true)
        click('add10_3')
        expect(row('Arcane Archer')).to include(goal: '3', cost: '', total: '30', full: true, warn: false)
        expect { click('add1_3') }.to raise_error(/no add1_3/)
      end

      it 'takes 1 and 10 ranks off from the row, never below none, and totals what is left' do
        click('add10_0')
        click('sub1_0')
        expect(row('Agility')).to include(goal: '9', cost: '2', total: '13')
        click('sub10_0')
        expect(row('Agility')).to include(goal: '0', cost: '1', total: '0')
        expect { click('sub1_0') }.to raise_error(/no sub1_0/)
        click('sub1_4')
        expect(row('Transcend Destiny')).to include(goal: '3', dir: :down, cost: '40', total: '60')
        click('add1_5')
        expect(row('Something New')).to include(goal: '1', total: '0+?')
      end

      it 'warns of what an Elite ability needs' do
        click('add1_2')
        expect(row('Arcane Scribe')[:warn]).to be(true)
        2.times { click('add10_1') }
        expect(row('Arcane Scribe')[:warn]).to be(false)
      end

      it 'sorts by a column, and a goal then changed leaves the rows where they are' do
        names = -> { suite.dialog_view[:tr][:rows].map { |r| r[:name] } }
        click('sort_ranks')
        click('sort_ranks')
        expect(names.call.first).to eq('Transcend Destiny')
        click('sort_goal')
        order = names.call
        click('add10_0')
        expect(names.call).to eq(order)
      end

      it 'sorts either way round from the Sort by list, which is how the keyboard does it' do
        names = -> { suite.dialog_view[:tr][:rows].map { |r| r[:name] } }
        list = nil
        draw = lambda do |value = nil|
          q = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
          tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, q, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
          list = tb.build.each.find { |c| c.cid.include?('select:dlg_tr_sort_') }
          next unless value

          tb.bindings.find { |(cid, event), _| cid == list.cid && event.to_s == 'change' }.last.call(Struct.new(:payload).new({ value: value }))
          suite.dialog_handle(q.pop) until q.empty?
        end
        pick = ->(value) { draw.call(value); draw.call }
        draw.call
        expect(list.props[:value]).to eq('')
        expect(list.props[:options].map { |o| o[:value] }).to eq([''] + suite::TRAINING_HEADS.keys.flat_map { |c| ["#{c}:asc", "#{c}:desc"] })
        expect(list.props[:options].map { |o| o[:label] }).to include('Ability A-Z', 'Ability Z-A', 'Ranks low-high', 'Ranks high-low')
        pick.('name:desc')
        expect(names.call.first).to eq('Transcend Destiny')
        expect(list.props[:value]).to eq('name:desc') # the entry shown is the order the list is in
        pick.('name:desc')
        expect(names.call.first).to eq('Transcend Destiny') # the same entry again: the same order
        pick.('name:asc')
        expect(names.call.first).to eq('Agility')
        pick.('ranks:desc')
        expect(names.call.first).to eq('Transcend Destiny')
        click('sort_ranks') # the mouse on the column's name still turns it round
        draw.call
        expect(list.props[:value]).to eq('ranks:asc')
        expect(names.call.last).to eq('Transcend Destiny')
      end
    end

    it 'takes a colour pasted into the colour box without Enter' do
      suite.dialog_open('highlights')
      suite.dialog_handle([:dialog, :select, suite::STORY_PRESET_TABLE.keys.index('exits')])
      paste = lambda do |value|
        q = Queue.new
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
        tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, q, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
        tb.build
        _, change = tb.bindings.find { |(cid, event), _| cid.include?('text_input:dlg_hex_') && event.to_s == 'change' }
        change.call(Struct.new(:payload).new({ value: value }))
        suite.dialog_handle(q.pop) until q.empty?
        suite.dialog_view[:presets]['exits']['color']
      end
      expect(paste.call('#7faaff')).to eq('#7faaff')
      expect(paste.call(' 3366CC ')).to eq('#3366cc')
      expect(paste.call('#7fa')).to eq('#3366cc') # a part of a colour waits
      expect(suite.dialog_view[:error]).to be_nil
      suite.dialog_handle([:dialog, :ok, {}])
      expect(suite.story_presets['exits']['color']).to eq('#3366cc')
    ensure
      settings.delete('presets')
    end

    it 'shows a see-through background\'s whole code, not the text color\'s look-alike' do
      saved = settings['saga']
      settings['saga'] = { 'highlights' => [{ 'src' => 'Alarm', 'pattern' => 'Alarm', 'scope' => 'line', 'color' => '#ff8040', 'background' => '#ff804040' }] }
      suite.dialog_open('highlights')
      suite.dialog_handle([:dialog, :tab, 1])
      suite.dialog_handle([:dialog, :select, 0])
      q = Queue.new
      field = lambda do
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
        tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, q, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
        doc = tb.build
        found = nil
        walk = lambda do |c|
          found = c if c.cid.to_s.include?('text_input:dlg_hex_')
          c.children.each(&walk)
        end
        walk.call(doc.respond_to?(:root) ? doc.root : doc)
        [found.props[:value], tb.bindings.find { |(cid, event), _| cid.include?('text_input:dlg_hex_') && event.to_s == 'change' }.last]
      end
      type = lambda do |text|
        field.call.last.call(Struct.new(:payload).new({ value: text }))
        suite.dialog_handle(q.pop) until q.empty?
      end
      expect(field.call.first).to eq('#ff8040')
      suite.dialog_handle([:dialog, :region, 'tgt_background'])
      expect(field.call.first).to eq('#ff804040')
      type.call('#ff8040') # the last two taken off, to type others
      expect(field.call.first).to eq('#ff804040')
      type.call('#ff804080')
      expect(field.call.first).to eq('#ff804080')
      type.call('#112233')
      expect(field.call.first).to eq('#112233')
    ensure
      suite.dialog_handle([:dialog, :cancel])
      settings['saga'] = saved
      suite.instance_variable_set(:@story_rules, nil)
    end

    it 'opens the window at a new SETTINGS size, keeping where it was' do
      was = suite.settings.slice('scale', 'window')
      allow(suite).to receive(:save_settings)
      suite.settings['window'] = { 'width' => 800, 'height' => 600, 'position' => [10, 20] }
      field = suite.settings_catalog.fetch('scale')
      suite.settings_save({ 'scale' => suite.settings['scale'].to_f + 0.5 }, [field])
      expect(suite.settings['window']).to eq('position' => [10, 20])
      # Moved or resized before closing: still only its place is kept.
      suite.remember_window(width: 800, height: 600, position: [30, 40])
      expect(suite.settings['window']).to eq('position' => [30, 40])
    ensure
      suite.instance_variable_set(:@scale_changed, nil)
      was.each { |k, v| suite.settings[k] = v }
    end
  end

  describe 'SETTINGS: the order of its tabs, and the Timers and Calendar tabs' do
    let(:settings) { suite.settings }
    let(:t) { ::LodeTimers }
    let(:dir) { Dir.mktmpdir('lode_tm') }
    let(:attrs) do
      %i[tracked ignored missing_position sort_mode name_display panel_headers macros category_headers cat_offense cat_defense cat_both
         show_bonuses manual_bonuses weapon_enchant show_totals show_bars zelnorn_bonus gemstones mystic_tattoo duration_width
         hide_arrows trandest_rank invoker_enabled duration_position duration_format abbr_mode]
    end
    let(:spells) { { '101' => [101, 'Spirit Warding I'], 'spirit warding i' => [101, 'Spirit Warding I'], '107' => [107, 'Spirit Warding II'], 'spirit warding ii' => [107, 'Spirit Warding II'] } }

    before do
      allow(suite).to receive(:msg)
      allow(suite).to receive(:voice_names).and_return([])
      @was = attrs.to_h { |a| [a, t.public_send(a)] }
      allow(t).to receive(:window_settings_path).and_return(File.join(dir, 'lichwindows.yaml'))
      allow(t).to receive(:spell_lookup) { |w| (s = spells[w.to_s.strip.downcase]) && Struct.new(:num, :name).new(*s) }
      t.load_settings!
      t.tracked = [101]
      @cal_was = settings.select { |k, _| k.start_with?('cal-') || k == 'settings-order' }
    end

    after do
      suite.dialog_close
      attrs.each { |a| t.public_send("#{a}=", @was[a]) }
      settings.delete_if { |k, _| k.start_with?('cal-') || k == 'settings-order' }
      settings.merge!(@cal_was)
      FileUtils.rm_rf(dir)
    end

    def dialog_tree
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
      tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, Queue.new, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
      tb.build.each.to_h { |c| [c.props[:key].to_s, c] }
    end

    def names = suite.dialog_view[:sections].map { |s| s[:name] }

    it 'keeps Frontend first and sorts the rest A-Z or Z-A, keeping the open tab and what was typed' do
      suite.dialog_open('settings')
      grouped = names
      suite.dialog_handle([:dialog, :stab, 'Timers'])
      suite.dialog_handle([:dialog, :settings_order, 'az', { 'story-times' => true }])
      expect(names.first).to eq('Frontend')
      expect(names.drop(1)).to eq(grouped.drop(1).sort_by(&:downcase))
      expect(suite.dialog_view[:values]['story-times']).to be(true)
      tree = dialog_tree
      tabs = tree.find { |k, _| k.start_with?('dlg_stabs_') }.last
      expect(tabs.props[:selected]).to eq(names.index('Timers'))
      expect(tree['dlg_s_order_az'].props[:variant].to_s).to eq('primary')
      suite.dialog_handle([:dialog, :settings_order, 'za', {}])
      expect(names.first).to eq('Frontend')
      expect(names.drop(1)).to eq(grouped.drop(1).sort_by(&:downcase).reverse)
      suite.dialog_handle([:dialog, :settings_order, 'grouped', {}])
      expect(names).to eq(grouped)
    end

    it 'makes each tab as tall as the list of tabs beside it' do
      suite.dialog_open('settings')
      heights = dialog_tree.select { |k, _| k.start_with?('dlg_ss_') }.map { |_, c| c.props[:height] }.uniq
      expect(heights).to eq([(names.size * suite::SETTINGS_TAB_H).round])
    end

    it 'gives every box to type in an example, and every option a label' do
      suite.dialog_open('settings')
      fields = suite.settings_section_fields(suite.dialog_view[:sections])
      fields.each { |f| expect(f[:label].to_s).not_to be_empty, f[:key] }
      typed = fields.reject { |f| %i[checkbox select number_input].include?(f[:type]) }
      expect(typed.map { |f| f[:key] }).to include('tm-tracked', 'tm-macros', 'tm-tattoo', 'cal-mine-text', 'background')
      typed.each { |f| expect(f[:example] || f[:placeholder]).to be_truthy, f[:key] }
      expect { dialog_tree }.not_to raise_error
    end

    it 'shows and saves every timer option the typed words set' do
      suite.dialog_open('settings')
      expect(suite.settings_value('tm-tracked')).to eq('101')
      suite.dialog_handle([:dialog, :ok, { 'tm-tracked' => "107\nSpirit Warding I", 'tm-macros' => "107: prep 107 > cast\nnonsense",
                                           'tm-ignored' => "Wall of Thorns\n", 'tm-gemstones' => 'Star Ruby | 10 pAS',
                                           'tm-pinned' => 'Surge of Strength | 20 pAS', 'tm-sort' => 'name_desc', 'tm-x' => false,
                                           'tm-bars' => true, 'tm-enchant' => 30, 'tm-tattoo' => '10 wisdom, 10 blunt weapons' }])
      expect(t.tracked.sort).to eq([101, 107])
      expect(t.macros).to eq(107 => 'prep 107 > cast')
      expect(suite).to have_received(:msg).with(/'nonsense' is not a spell number/)
      expect(t.ignored).to eq(['wall of thorns'])
      expect(t.gemstones.values.first).to include('name' => 'Star Ruby', 'text' => '10 pAS')
      expect(t.manual_bonuses).to eq('surge of strength' => '20 pAS')
      expect([t.sort_mode, t.hide_arrows, t.show_bars, t.weapon_enchant]).to eq(['name_desc', true, true, 30])
      expect(suite.settings_value('tm-tattoo')).to match(/\A10 wisdom, 10 /)
      expect(YAML.safe_load(File.read(t.window_settings_path), permitted_classes: [Symbol])['timers']['sort_mode']).to eq('name_desc')
      suite.dialog_open('settings')
      suite.dialog_handle([:dialog, :ok, { 'tm-tracked' => '107', 'tm-macros' => '', 'tm-gemstones' => '', 'tm-tattoo' => '' }])
      expect([t.tracked, t.macros, t.gemstones]).to eq([[107], {}, {}])
      expect(suite.settings_value('tm-tattoo')).to eq('')
    end

    it 'offers the timer actions and every timer option from the TIMERS right-click menu' do
      events = []
      allow(suite).to receive(:command_queue).and_return(events)
      suite.instance_variable_set(:@own_timers, true)
      suite.dialog_handle([:dialog, :timer_action, 'track all'])
      suite.dialog_handle([:dialog, :timer_action, 'nonsense'])
      expect(events).to eq([[:timers, '*lode track all']])
      suite.dialog_handle([:dialog, :settings_at, 'Timers'])
      expect(suite.dialog_view[:stab]).to eq('Timers')
    ensure
      suite.instance_variable_set(:@own_timers, false)
    end

    it 'turns alarms off, puts removed events back and edits your own events from the Calendar tab' do
      settings['cal-alarms'] = [{ 'key' => 'a|2000000000', 'title' => 'Moot', 'start' => 2_000_000_000, 'fired' => [] }]
      settings['cal-hidden'] = [{ 'key' => 'b|2000000000', 'title' => 'Fair', 'start' => 2_000_000_000, 'finish' => 2_000_003_600 }]
      settings['cal-mine'] = [{ 'id' => 1, 'title' => 'Guild night', 'date' => '2030-01-04', 'time' => '20:00', 'minutes' => 120,
                                'where' => 'Lich 1438', 'repeat' => 'weekly' }]
      suite.dialog_open('settings')
      keys = suite.settings_section_fields(suite.dialog_view[:sections]).map { |f| f[:key] }
      al = keys.grep(/\Acal-al-/)
      hd = keys.grep(/\Acal-hd-/)
      expect([al.size, hd.size]).to eq([1, 1])
      expect(suite.settings_value('cal-mine-text')).to eq('weekly 2030-01-04 20:00-22:00 Guild night @ Lich 1438')
      suite.dialog_handle([:dialog, :ok, { al[0] => false, hd[0] => false, 'cal-warn-5' => false,
                                           'cal-mine-text' => "weekly 2030-01-04 20:00-22:00 Guild night @ Lich 1438\ndaily tomorrow 9pm Hunt" }])
      expect(suite.cal_alarms).to be_empty
      expect(suite.cal_hidden).to be_empty
      expect(suite.cal_warn_minutes).to eq([60, 45, 30, 15])
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(['Guild night', 'Hunt'])
      suite.dialog_open('settings')
      suite.dialog_handle([:dialog, :ok, { 'cal-mine-text' => 'daily tomorrow 21:00 Hunt' }])
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(['Hunt'])
    end

    it 'leaves alone on Okay what changed elsewhere while SETTINGS was open' do
      settings['cal-mine'] = [{ 'id' => 1, 'title' => 'Guild night', 'date' => '2030-01-04', 'time' => '20:00', 'minutes' => 60 }]
      suite.dialog_open('settings')
      shown = suite.dialog_view[:values].dup # what the page sends back when nothing was touched
      suite.cal_add('2030-02-01 9pm Hunt') # typed while SETTINGS is open
      t.tracked = [101, 107]
      settings['cal-show-houses'] = false
      suite.dialog_handle([:dialog, :ok, shown])
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(['Guild night', 'Hunt'])
      expect(t.tracked.sort).to eq([101, 107])
      expect(suite.cal_on?('houses')).to be(false)
      # A box that was changed is still saved, over what changed elsewhere.
      suite.dialog_open('settings')
      shown = suite.dialog_view[:values].dup
      t.tracked = [101]
      suite.dialog_handle([:dialog, :ok, shown.merge('tm-tracked' => '107', 'cal-show-houses' => true)])
      expect(t.tracked).to eq([107])
      expect(suite.cal_on?('houses')).to be(true)
    end

    it 'keeps your own event when the line it was changed to has a mistake' do
      settings['cal-mine'] = [{ 'id' => 1, 'title' => 'Moot', 'date' => '2030-01-04', 'time' => '20:00', 'minutes' => 60 },
                              { 'id' => 2, 'title' => 'Fair', 'date' => '2030-01-05', 'time' => '20:00', 'minutes' => 60 }]
      suite.dialog_open('settings')
      suite.dialog_handle([:dialog, :ok, { 'cal-mine-text' => "4 Jan 8 pm sharp Moot\n2030-03-01 8pm Later" }])
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(%w[Moot Fair])
      expect(suite).to have_received(:msg).with(/'4 Jan 8 pm sharp Moot' was not added/)
      expect(suite).to have_received(:msg).with(/left as they were/)
      expect(suite).not_to have_received(:msg).with(/is deleted/)
    end

    it 'brings the old calendar panel\'s settings over before SETTINGS can change the calendar' do
      settings.delete('cal-carried')
      old = { 'my_events' => [{ 'id' => 1, 'title' => 'Old panel event', 'date' => '2030-01-04', 'time' => '20:00', 'minutes' => 60 }],
              'my_next_id' => 2, 'calendars' => suite::CAL_KEYS }
      stub_const('Lich::Common::Settings', Class.new { def self.current_script_settings(*, **) = {} })
      allow(Lich::Common::Settings).to receive(:current_script_settings) { |_scope, script_name:| script_name == 'calendar_sagapanel' ? old : {} }
      stub_const('Lode::CharSettings', { settings: {} }.tap { |h| h.define_singleton_method(:active_scope) { 'GSIV:Test' } })
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:cal_dir).and_return(dir)
      suite.dialog_open('settings') # the Calendar tab is built: the old panel's settings are in
      expect(settings['cal-carried']).to be(true)
      expect(suite.settings_value('cal-mine-text')).to match(/Old panel event/)
      suite.cal_add('2030-02-01 9pm Hunt')
      suite.dialog_handle([:dialog, :ok, { 'cal-show-houses' => false }])
      suite.instance_variable_set(:@cal_loaded, nil)
      suite.cal_load! # the part is shown for the first time
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(['Old panel event', 'Hunt'])
      expect(suite.cal_on?('houses')).to be(false)
    ensure
      %i[@cal_loaded @cal_events @cal_loaded_at @cal_retries @cal_mine].each { |v| suite.instance_variable_set(v, nil) }
    end
  end

  describe 'the resolution layouts' do
    it 'keeps the fight around the story: roundtime under the bars, every part but Battle, Bigshot, the calendar, the inventory and the hotbars on the large ones' do
      suite::BOARDS.each do |key, _name, _kind, width, height|
        r = suite.board_defaults(key)
        board_h = height - suite::BOARD_CHROME - suite::L6_TOP
        expect(r.values.all? { |x, y, w, h| x >= 0 && y >= 0 && x + w <= width && y + h <= board_h }).to be(true), key
        expect(r.keys).to include('story', 'prompt', 'bars', 'rt', 'doll', 'creatures', 'hazards'), key
        expect(r['rt'][0]).to eq(r['bars'][0]), key
        expect(r).not_to have_key('bigshot')
        expect(r.keys.sort).to eq((suite::L6_IDS - %w[battle bigshot calendar inventory hotbar hotmagic hotfav hotmagic2 hotmagic3] - suite::ESP_CHANNELS.keys).sort), key unless suite::BOARDS_SMALL.include?(key)
      end
      expect(suite::BOARD_KEYS).to include('d3840x2160', 'v2160x3840')
    end
  end

  describe 'the Gem Onslaught in the calendar' do
    let(:cw) { LodeCreatures }
    let(:t0) { Time.utc(2026, 12, 23, 18, 11, 41) }
    let(:ivars) { %i[@cw_onslaught_active @cw_onslaught_location @cw_onslaught_remaining @cw_onslaught_next_at @cw_onslaught_end_at @cw_onslaught_started_at @cw_onslaught_town @cw_onslaught_ask_at] }

    def at(time) = allow(Time).to receive(:now).and_return(time)

    around do |example|
      saved = ivars.to_h { |v| [v, cw.instance_variable_get(v)] }
      ivars.each { |v| cw.instance_variable_set(v, nil) }
      shown = suite.settings['cal-show-onslaught']
      example.run
    ensure
      saved.each { |v, x| cw.instance_variable_set(v, x) }
      suite.settings['cal-show-onslaught'] = shown
    end

    before { allow(cw).to receive(:reset_empyrean_counts!) }

    it 'turns the next start into one event, the same one whenever the game is asked again' do
      at(t0)
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      ev = suite.cal_onslaught_events.first
      expect(ev.summary).to eq('Next Empyrean Attack')
      expect(LodeCalendarEngine.to_time(ev.start)).to eq(Time.utc(2026, 12, 23, 18, 22))
      expect(ev.finish).to eq(4 * 3600)
      at(t0 + 61)
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (9 minutes, 19 seconds from now).')
      expect(suite.cal_onslaught_events.first.uid).to eq(ev.uid)
    end

    it 'keeps the start once it begins, and ends it when the game says' do
      at(t0)
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      at(Time.utc(2026, 12, 23, 18, 23, 8))
      cw.onslaught_heard("Far above Kharag 'doth Dzulthu, three immense blue-grey skyships cut across the sky, their jagged silhouettes trailing steam as they soar.")
      at(Time.utc(2026, 12, 23, 18, 23, 24))
      cw.parse_onslaught_text('There is currently an Onslaught active somewhere around The Hive.  It will be active for 3 hours, 59 minutes, 10 seconds.')
      ev = suite.cal_onslaught_events.first
      expect(LodeCalendarEngine.to_time(ev.start)).to eq(Time.utc(2026, 12, 23, 18, 22))
      expect(LodeCalendarEngine.to_time(ev.start) + ev.finish).to eq(Time.utc(2026, 12, 23, 22, 23))
      expect(ev.location).to eq("The Hive, over Kharag 'doth Dzulthu")
    end

    it 'takes an early start as now, in either order, and drops its alarm' do
      sched = 'There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:42 (30 minutes, 19 seconds from now).'
      ships = 'Far above Icemule Trace, three immense blue-grey skyships cut across the sky, their jagged silhouettes trailing steam as they soar.'
      on = 'There is currently an Onslaught active somewhere around The Hive.  It will be active for 3 hours, 59 minutes, 10 seconds.'
      [[ships, on], [on, ships]].each do |first, second|
        ivars.each { |v| cw.instance_variable_set(v, nil) }
        at(t0)
        cw.parse_onslaught_text(sched)
        [[first, t0 + 10], [second, t0 + 26]].each do |line, time|
          at(time)
          line == ships ? cw.onslaught_heard(line) : cw.parse_onslaught_text(line)
          expect(cw.onslaught_event.first).to be <= time
        end
      end
    end

    it 'drops the alarm on a start still ahead once the skyships come early and the game says it is on' do
      at(t0)
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg)
      was = suite.settings['cal-alarms']
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:42 (30 minutes, 19 seconds from now).')
      occ = LodeCalendarEngine.occurrences(suite.cal_onslaught_events, t0, t0 + 86_400).first
      suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ)]
      suite.onslaught_seen
      cw.onslaught_heard('Far above Icemule Trace, three immense blue-grey skyships cut across the sky, their jagged silhouettes trailing steam as they soar.')
      at(t0 + 16)
      cw.parse_onslaught_text('There is currently an Onslaught active somewhere around The Hive.  It will be active for 3 hours, 59 minutes, 10 seconds.')
      suite.onslaught_seen
      expect(suite.cal_alarms).to be_empty
    ensure
      suite.settings['cal-alarms'] = was
    end

    it 'takes the same start worked out a minute apart for the same one, its alarm still rung' do
      said = []
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg) { |text| said << text }
      was = suite.settings['cal-alarms']
      start = Time.utc(2026, 12, 23, 18, 42, 29.76r)
      ask = lambda do |time, delay| # the game counts whole seconds; its answer takes a moment to get here
        at(time + delay)
        left = (start - time).floor
        cw.parse_onslaught_text("There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:42 (#{left / 60} minutes, #{left % 60} seconds from now).")
        suite.onslaught_seen
      end
      ask.(t0, 0.05)
      occ = LodeCalendarEngine.occurrences(suite.cal_onslaught_events, t0, t0 + 86_400).first
      suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ, [30])]
      starts = [[0, 0.05], [0.7, 0.9], [0, 0.1], [0.7, 0.8], [0, 0.05]].each_with_index.map do |(part, delay), i|
        ask.(t0 + (60 * i) + part, delay)
        suite.cal_alarms.map { |a| a['start'] }.first
      end
      expect(starts.uniq.size).to eq(2) # it did come out both ways
      expect(suite.cal_alarms.map { |a| a['fired'] }).to eq([[30]])
      expect(said).to be_empty
      start += 300 # and one that did move
      ask.(t0 + 360, 0.05)
      expect(suite.cal_alarms.map { |a| a['fired'] }).to eq([[]])
      expect(said.last).to include('the Onslaught moved to')
    ensure
      suite.settings['cal-alarms'] = was
    end

    it 'asks the game after every wording of the skyships coming and going' do
      hooks = {}
      stub_const('DownstreamHook', Class.new do
        define_singleton_method(:add) { |name, action, **_| hooks[name] = action }
        define_singleton_method(:remove) { |name| hooks.delete(name) }
      end)
      stub_const('Room', Module.new.tap { |m| m.define_singleton_method(:current) { nil } })
      allow(cw).to receive_messages(load_settings!: nil, ensure_runtime_state!: nil, reset_bounty_origin_context!: nil, capture_bounty_origin_context: nil,
                                    parse_bounty_from_checkbounty: nil, bounty_state_signature: nil, push_recent_line: nil, track_panic_line: nil)
      ran = suite.instance_variable_get(:@own_creatures)
      suite.start_creatures
      at(t0)
      steam = 'their jagged silhouettes trailing steam as they soar.'
      { "Far above Icemule Trace, three immense blue-grey skyships cut across the sky, #{steam}"        => [true, 'Icemule Trace'],
        "Far overhead, three immense blue-grey skyships cut across the sky, #{steam}"                    => [true, nil],
        'Far above Icemule Trace, three immense blue-grey Empyrean skyships depart, smoke-streaked and torn as though fresh from battle.' => [nil, nil],
        'Far overhead, three immense blue-grey Empyrean skyships pass by, smoke-streaked and torn as though fresh from battle.' => [nil, nil],
        'A deep, uneasy thrum rolls through the space around you, punctuated by weary metallic groans.'  => [nil, nil],
        'Faint vibrations roll through the space around you, punctuated by weary metallic groans.'       => [nil, nil] }.each do |line, (on, town)|
        ivars.each { |v| cw.instance_variable_set(v, nil) }
        hooks.fetch(suite::CREATURE_HOOK).call("<pushBold/>#{line}\r\n")
        expect(cw.instance_variable_get(:@cw_onslaught_ask_at)).to eq(t0 + 20), line
        expect([cw.instance_variable_get(:@cw_onslaught_active), cw.instance_variable_get(:@cw_onslaught_town)]).to eq([on, town]), line
      end
      ivars.each { |v| cw.instance_variable_set(v, nil) }
      hooks.fetch(suite::CREATURE_HOOK).call(%(<a exist="-1" noun="Pel">Pel</a> says, "Far overhead, three immense blue-grey skyships depart."\r\n))
      expect(cw.instance_variable_get(:@cw_onslaught_ask_at)).to be_nil
    ensure
      suite.instance_variable_set(:@own_creatures, ran)
    end

    it 'waits out a retry after a missed answer even when the start or end has gone by' do
      at(t0)
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      start = Time.utc(2026, 12, 23, 18, 22)
      cw.instance_variable_set(:@cw_onslaught_ask_at, start + 220) # missed at start + 100
      expect(cw.onslaught_ask_due?(start + 160, start + 100)).to be(false)
      expect(cw.onslaught_ask_due?(start + 221, start + 100)).to be(true)
      cw.parse_onslaught_text('There is currently an Onslaught active somewhere around The Hive.  It will be active for 1 minute, 0 seconds.')
      finish = cw.onslaught_event[1]
      cw.instance_variable_set(:@cw_onslaught_ask_at, finish + 300)
      expect(cw.onslaught_ask_due?(finish + 200, finish + 100)).to be(false)
      expect(cw.onslaught_ask_due?(finish + 301, finish + 100)).to be(true)
    end

    it 'asks the game only when something is due' do
      at(t0)
      expect(cw.onslaught_ask_due?(t0, Time.at(0))).to be(true) # LODE just started
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      expect(cw.onslaught_ask_due?(t0 + 300, t0)).to be(false) # the time is known
      expect(cw.onslaught_ask_due?(t0 + 30, t0)).to be(false)
      start = Time.utc(2026, 12, 23, 18, 22)
      expect(cw.onslaught_ask_due?(start + 30, t0)).to be(false)
      expect(cw.onslaught_ask_due?(start + 61, t0)).to be(true) # a minute after it should have begun
      # The skyships: ask soon, but never twice within a minute.
      at(t0 + 400)
      cw.onslaught_heard('Far above Icemule Trace, three immense blue-grey skyships cut across the sky, their jagged silhouettes trailing steam as they soar.')
      expect(cw.onslaught_ask_due?(t0 + 425, t0 + 380)).to be(false)
      expect(cw.onslaught_ask_due?(t0 + 445, t0 + 380)).to be(true)
      # Nothing due at all: the safety check after three hours.
      cw.instance_variable_set(:@cw_onslaught_ask_at, nil)
      cw.instance_variable_set(:@cw_onslaught_next_at, t0 + 86_400)
      expect(cw.onslaught_ask_due?(t0 + 3 * 3600 - 1, t0)).to be(false)
      expect(cw.onslaught_ask_due?(t0 + 3 * 3600, t0)).to be(true)
    end

    it 'reads its answer with a held story line glued in front, and asks again soon when none came' do
      hooks = {}
      stub_const('DownstreamHook', Class.new do
        define_singleton_method(:add) { |name, action| hooks[name] = action }
        define_singleton_method(:remove) { |name| hooks.delete(name) }
      end)
      seen = []
      cw.define_singleton_method(:silence_me) { nil }
      cw.define_singleton_method(:echo) { |*| nil }
      cw.define_singleton_method(:sleep) { |*| nil }
      cw.define_singleton_method(:put) do |_|
        hook = hooks['lode_onslaught_capture']
        seen << hook.call("<a exist=\"-1\" noun=\"Pel\">Pel</a> nods.\r\nThere is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).\r\n")
        seen << hook.call("Codices found this week: 3/10\r\n")
      end
      Thread.current[:t72] = t0
      allow(Time).to receive(:now) { Thread.current[:t72] += 0.01 }
      cw.refresh_onslaught!
      expect(seen).to eq(["<a exist=\"-1\" noun=\"Pel\">Pel</a> nods.\r\n", nil])
      expect(cw.onslaught_event.first).to eq(Time.utc(2026, 12, 23, 18, 22))
      # No answer: asked again in two minutes, not three hours.
      cw.define_singleton_method(:put) { |_| nil }
      allow(Time).to receive(:now) { Thread.current[:t72] += 1 }
      cw.refresh_onslaught!
      expect(cw.onslaught_ask_due?(t0 + 200, t0 + 10)).to be(true)
    ensure
      %i[silence_me echo sleep put].each { |m| cw.singleton_class.send(:remove_method, m) if cw.singleton_methods(false).include?(m) }
      cw.instance_variable_set(:@cw_onslaught_misses, nil)
    end

    it 'moves an alarm with the start when the game gives another, and drops it when it began' do
      at(t0)
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg)
      was = suite.settings['cal-alarms']
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      occ = LodeCalendarEngine.occurrences(suite.cal_onslaught_events, t0, t0 + 86_400).first
      suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ), { 'key' => 'a|2000000000', 'calendar' => 'mine', 'title' => 'Moot', 'start' => 2_000_000_000, 'fired' => [] }]
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 15:22 (1 hour, 10 minutes, 19 seconds from now).')
      suite.onslaught_seen
      moved = suite.cal_alarms.find { |a| a['calendar'] == 'onslaught' }
      expect(moved['start']).to eq(Time.utc(2026, 12, 23, 19, 22).to_i)
      now = LodeCalendarEngine.occurrences(suite.cal_onslaught_events, t0, t0 + 86_400).first
      expect(suite.cal_alarm?(now)).to be(true)
      expect(suite.cal_alarms.map { |a| a['title'] }).to include('Moot')
      # It began early: the alarm is done.
      cw.parse_onslaught_text('There is currently an Onslaught active somewhere around The Hive.  It will be active for 3 hours, 59 minutes, 10 seconds.')
      suite.onslaught_seen
      expect(suite.cal_alarms.map { |a| a['title'] }).to eq(['Moot'])
    ensure
      suite.settings['cal-alarms'] = was
    end

    it 'still follows one that is on to its end with its calendar hidden' do
      cw.parse_onslaught_text('There is currently an Onslaught active somewhere around The Hive.  It will be active for 3 hours, 59 minutes, 10 seconds.')
      expect(cw.onslaught_active?).to be(true)
      suite.settings['cal-show-onslaught'] = false
      kept = %i[@own_creatures @creature_clock].to_h { |k| [k, suite.instance_variable_get(k)] }
      suite.instance_variable_set(:@own_creatures, true)
      suite.instance_variable_set(:@creature_clock, { bounty: Time.now, onslaught: Time.at(0) })
      allow(cw).to receive_messages(dead_creatures_now: [], onslaught_timer_enabled: true)
      %i[assign_sequence_numbers! update_target_kills reset_kill_metrics_if_inactive track_owned_room_kills track_empyrean_kills].each { |m| allow(cw).to receive(m) }
      allow(suite).to receive(:onslaught_seen)
      allow(suite).to receive(:quiet_job) { |&b| b.call }
      allow(cw).to receive(:refresh_onslaught!).and_return(true)
      allow(suite).to receive(:debug) { |m| raise m }
      stub_const('GameObj', Module.new.tap { |m| m.define_singleton_method(:targets) { [] } })
      stub_const('Script', Module.new.tap { |m| m.define_singleton_method(:running?) { |_| false } })
      suite.creatures_tick
      expect(cw).to have_received(:refresh_onslaught!)
      kept.each { |k, v| suite.instance_variable_set(k, v) }
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      expect(cw).to have_received(:reset_empyrean_counts!)
      expect(cw.onslaught_active?).to be(false)
    end

    it 'shows on the calendar, and no longer above the creatures' do
      at(t0)
      cw.parse_onslaught_text('There is no Onslaught currently active.  The next one is scheduled to occur on Leyan, Eorgaen 23rd at 14:22 (10 minutes, 19 seconds from now).')
      suite.settings['cal-show-onslaught'] = true
      expect(suite.cal_events.map(&:cal)).to include('onslaught')
      suite.settings['cal-show-onslaught'] = false
      expect(suite.cal_events.map(&:cal)).not_to include('onslaught')
      allow(cw).to receive_messages(bounty_task_line: 'Hunt wargs', bounty_status_line: '', bounty_complete?: false, bounty_action_line: nil, bounty_action_cmd: nil)
      lines, = suite.bounty_lines(cw)
      expect(lines.map(&:first).join).not_to match(/onslaught/i)
    end

    it 'puts an event title on a line of its own when CALENDAR is too narrow, never a backward region' do
      ln = { k: :event, ref: 'r1', time: '2:22 PM', title: '[General] Moot', alarm: false }
      (60..400).step(5).each do |w|
        l = []
        suite.cal_lines_layers(l, [ln], 0, w)
        l.select { |x| x[:kind] == :region }.each { |r| expect(r[:x2]).to be > r[:x1], "#{w} #{r[:key]}" }
        l.select { |x| x[:kind].to_s == 'label' }.each { |x| expect(x[:w]).to be_positive, "#{w} #{x[:text]}" }
        title = l.find { |x| x[:kind] == :region && x[:key].start_with?('cal_e_') }
        expect(title[:x2] - title[:x1]).to be >= 40, w.to_s
        expect(title[:y1]).to eq(suite.row_px), w.to_s if w == 60
        expect(title[:y1]).to eq(0), w.to_s if w == 400
      end
    end

    it 'puts BY CALENDAR, the heading and the time on the first row when there is room, and under the buttons when not' do
      m = { view: 'upcoming', back: false, nav: false, group_chip: true, grouped: false, heading: 'Next 7 days', status: '7:17 AM CST, updated 4 min ago', lines: [] }
      draw = lambda do |w|
        l = []
        suite.calendar_layers(l, spec.art, m, w, 300)
        at = ->(text) { l.find { |x| x[:text] == text } }
        top = l.find { |x| x[:kind] == :region && x[:key] == 'cal_v_upcoming' }[:y1]
        [top, l.find { |x| x[:kind] == :region && x[:key] == 'cal_group' }, at.('Next 7 days'), at.(m[:status]), l]
      end
      top, chip, heading, status, all = draw.(1300)
      expect(chip[:y1]).to eq(top)
      expect([heading[:y], status[:y]]).to all(be_between(top, top + 4)) # (words sit a little lower in a row than its buttons)
      expect(chip[:x2]).to be < heading[:x]
      expect(heading[:x] + heading[:w]).to be <= status[:x]
      expect(status[:x] + status[:w]).to be <= 1300
      expect(all.count { |x| x[:text] == 'Next 7 days' }).to eq(1)
      top, chip, heading, status, = draw.(600) # the buttons fit one row, the words do not: as before
      expect(chip[:y1]).to be > top
      expect(heading[:y]).to be > chip[:y1]
      expect(status[:y]).to be > heading[:y]
    end

    it 'folds its buttons behind MENU when narrow, beside BACK, so the event shows' do
      d = { ref: 'aaaaaaaaaaaa', title: '[Prime] Crimson Legion - Drill', when: 'Thu Dec 24, 2026, 8:00 PM - 9:00 PM CST', where: 'Town square',
            calendar: 'Prime', alarm: false, mine: nil, rooms: [], description: [] }
      m = { view: 'event', back: true, nav: false, group_chip: false, heading: 'Event', status: '8:21 PM CST, updated 3 min ago', detail: d }
      draw = lambda do |w, model|
        l = []
        suite.calendar_layers(l, spec.art, model, w, 300)
        l.select { |x| x[:kind] == :region }.to_h { |x| [x[:key], x] }
      end
      [false, true].each do |big|
        Thread.current[:lode_chip] = big
        wide = draw.(600, m)
        expect(wide.keys).to include('cal_v_upcoming', 'cal_refresh', 'cal_options', 'cal_back'), big.to_s
        expect(wide.keys).not_to include('cal_tools', 'cal_status')
        narrow = draw.(120, m)
        expect(narrow.keys).to include('cal_tools', 'cal_back', 'cal_status', 'cal_h_aaaaaaaaaaaa')
        expect(narrow.keys).not_to include('cal_v_upcoming', 'cal_options')
        expect(narrow['cal_back'][:y1]).to eq(narrow['cal_tools'][:y1])
        expect(narrow['cal_status'][:label]).to eq(m[:status])
        opened = draw.(120, m.merge(tools_open: true))
        expect(opened.keys).to include('cal_tools', 'cal_v_upcoming', 'cal_refresh', 'cal_options', 'cal_back')
        expect(opened['cal_tools'][:activates]).to be(true)
      end
      allow(suite).to receive(:cal_changed)
      allow(suite).to receive(:cal_back!)
      suite.instance_variable_set(:@cal_tools_open, nil)
      suite.cal_click('cal_tools')
      expect(suite.instance_variable_get(:@cal_tools_open)).to be(true)
      suite.cal_click('cal_back')
      expect(suite.instance_variable_get(:@cal_tools_open)).to be(false)
      expect(suite).to have_received(:cal_back!)
      suite.cal_click('cal_tools')
      suite.cal_click('cal_tools')
      expect(suite.instance_variable_get(:@cal_tools_open)).to be(false)
    ensure
      Thread.current[:lode_chip] = nil
      suite.instance_variable_set(:@cal_tools_open, nil)
    end

    it 'keeps or folds its buttons the same whether or not the calendars are downloading' do
      tools = ->(word) { suite::CAL_VIEWS.map { |v| [v.upcase] } + [['+ ADD'], [word], ['OPTIONS']] }
      w = (60..400).find { |x| suite.cal_chip_rows(tools.('REFRESH'), x) <= 2 && suite.cal_chip_rows(tools.('UPDATING'), x) > 2 }
      expect(w).not_to be_nil
      m = { view: 'upcoming', back: false, nav: false, group_chip: false, heading: 'Upcoming', status: 'now', lines: [] }
      [false, true].each do |downloading|
        l = []
        suite.calendar_layers(l, spec.art, m.merge(downloading: downloading), w, 300)
        expect(l.map { |x| x[:key] }).to include('cal_tools'), downloading.to_s
      end
    end

    it 'says in its help what --onslaught does now' do
      said = []
      allow(suite).to receive(:msg)
      allow(suite).to receive(:respond) { |t = ''| said << t.to_s }
      suite.help
      line = said.find { |t| t.include?('--onslaught') }
      expect(line).to include('calendar')
      expect(line).not_to include('every minute')
    end

    describe 'text highlights' do
      let(:title) { '[Onslaught] Next Empyrean Attack (in 10m)' }
      let(:red) { suite.rgb(255, 0, 0) }

      around do |example|
        saved = suite.settings['saga']
        example.run
      ensure
        suite.settings['saga'] = saved
        suite.instance_variable_set(:@story_rules, nil)
      end

      def drawn_with(rule, width: 600, **line)
        suite.settings['saga'] = { 'highlights' => [rule] }
        suite.instance_variable_set(:@story_rules, nil)
        ln = { k: :event, ref: 'r1', time: '2:22 PM', title: title, note: ' (in 10m)', art: 'portal.onslaught', alarm: nil }
        l = []
        suite.cal_lines_layers(l, [ln.merge(line, suite.cal_highlight(title))], 0, width, spec.art)
        l
      end

      def lit(layers) = layers.select { |x| x[:kind] == :label && x[:foreground] == red }.map { |x| x[:text] }

      it 'colours only the words matched, beside the pictures and without them' do
        expect(lit(drawn_with({ 'src' => '\[Onslaught\]', 'flags' => 'i', 'color' => '#ff0000', 'scope' => 'match' }))).to eq(['[Onslaught]'])
        rule = { 'src' => 'Empyrean', 'color' => '#ff0000', 'scope' => 'match' }
        expect(lit(drawn_with(rule))).to eq(['Empyrean'])
        expect(lit(drawn_with(rule, art: nil))).to eq(['Empyrean'])
        expect(lit(drawn_with({ 'src' => 'in 10m', 'color' => '#ff0000', 'scope' => 'match' }))).to eq(['in 10m'])
      end

      it 'colours the whole event for a whole-line highlight, its background under the row the title is on' do
        rule = { 'src' => 'Onslaught', 'color' => '#ff0000', 'background' => '#0000ff', 'scope' => 'line' }
        blue = suite.rgb(0, 0, 255)
        [[600, 0], [120, suite.row_px]].each do |width, y|
          l = drawn_with(rule, width: width)
          back = l.select { |x| x[:kind] == :rectangle && x[:color] == blue }
          expect(back.map { |x| [x[:x], x[:y], x[:w]] }).to eq([[0, y, width]])
          expect(lit(l)).to include('[Onslaught]')
          expect(l.find { |x| x[:text] == '2:22 PM' }[:foreground]).to eq(suite::CAPTION)
        end
      end

      it 'leaves an event no highlight matches as it was' do
        expect(lit(drawn_with({ 'src' => 'Kamphorena', 'color' => '#ff0000', 'scope' => 'match' }))).to eq([])
        expect(suite.cal_highlight(title)).to eq({})
      end
    end

    it 'draws the onslaught picture either side of its name, and none in a text window' do
      ln = { k: :event, ref: 'r1', time: '2:22 PM', title: '[Onslaught] Next Empyrean Attack (in 10m)', note: ' (in 10m)',
             art: 'portal.onslaught', alarm: nil }
      l = []
      suite.cal_lines_layers(l, [ln], 0, 600, spec.art)
      pics = l.select { |x| x[:kind].to_s == 'image' }
      texts = l.select { |x| x[:kind].to_s == 'label' }
      expect(texts.map { |x| x[:text] }).to include('[Onslaught]', 'Next Empyrean Attack', '(in 10m)')
      name = texts.find { |x| x[:text] == 'Next Empyrean Attack' }
      expect(pics.map { |x| x[:x] <=> name[:x] }).to eq([-1, 1])
      expect(pics.map { |x| x[:src] }.uniq.size).to eq(1)
      l = []
      suite.cal_lines_layers(l, [ln.merge(art: nil)], 0, 600, spec.art)
      expect(l.count { |x| x[:kind].to_s == 'image' }).to eq(0)
      expect(l.map { |x| x[:text] }).to include('[Onslaught] Next Empyrean Attack (in 10m)')
      l = []
      Thread.current[:lode_status] = 'text'
      suite.cal_lines_layers(l, [ln], 0, 600, spec.art)
      expect(l.count { |x| x[:kind].to_s == 'image' }).to eq(0)
    ensure
      Thread.current[:lode_status] = nil
    end
  end

  describe 'bounty button navigation' do
    let(:creatures) { LodeCreatures }
    let(:commands) { [] }
    let(:messages) { [] }

    before do
      stub_const('Script', LichStub::Script)
      allow(Script).to receive(:running).and_return([])
      allow(creatures).to receive(:running?).with('go2').and_return(false)
      allow(creatures).to receive(:refresh_bounty_ui)
      allow(creatures).to receive(:put) { |command| commands << command }
      allow(creatures).to receive(:respond) { |message| messages << message }
    end

    def click_bounty_button(command)
      previous = %i[@own_creatures @creature_clock].to_h { |key| [key, suite.instance_variable_get(key)] }
      suite.instance_variable_set(:@own_creatures, true)
      suite.instance_variable_set(:@creature_clock, {})
      allow(creatures).to receive(:bounty_action_cmd).and_return(command)
      suite.handle_region('cw_action').value
    ensure
      previous.each { |key, value| suite.instance_variable_set(key, value) }
    end

    it 'stows and asks after a successful guild trip only' do
      npc = double('taskmaster')
      allow(creatures).to receive(:find_origin_turnin_npc).and_return(npc)
      allow(creatures).to receive(:ask_bounty_and_sync) { |target| commands << [:ask, target] }
      allow(Script).to receive(:run).with('go2', 'advguild').and_return(nil, double('finished go2'))

      click_bounty_button('bounty:guild')
      refused_commands = commands.dup
      commands.clear
      click_bounty_button('bounty:guild')

      expect([refused_commands, commands]).to eq([[], ['stow all', [:ask, npc]]])
      expect(messages).to contain_exactly(/go2 did not start.*press the bounty button again/)
    end

    it 'stops before stowing or looking for the gem dealer when go2 misses the configured shop' do
      previous = %i[@cw_bounty_task_type @cw_bounty_location].to_h { |key| [key, creatures.instance_variable_get(key)] }
      creatures.instance_variable_set(:@cw_bounty_task_type, :gem)
      creatures.instance_variable_set(:@cw_bounty_location, 'Cold River')
      stub_const('Room', class_double('Room', current: double('wrong room', id: 1, uid: [2], title: 'Wrong room')))
      allow(creatures).to receive(:capture_gem_origin_context)
      allow(creatures).to receive(:find_origin_gem_npc)
      allow(Script).to receive(:run).with('go2', 'u7503259').and_return(double('finished go2'))

      click_bounty_button('bounty:gem')

      expect(commands).to be_empty
      expect(creatures).not_to have_received(:find_origin_gem_npc)
      expect(messages).to contain_exactly(/go2 did not reach u7503259.*press the bounty button again/)
    ensure
      previous.each { |key, value| creatures.instance_variable_set(key, value) }
    end
  end

  describe 'the CALENDAR part' do
    let(:shown) { { rects: { 'calendar' => [0, 0, 300, 320] } } }
    let(:stamp) { ->(t) { t.utc.strftime('%Y%m%dT%H%M%SZ') } }
    let(:soon) { Time.at((Time.now.to_i / 3600 + 26) * 3600) } # tomorrow, on the hour
    let(:ics) do
      <<~ICS
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:night@x
        SUMMARY:Rogue Guild Night
        DTSTART:#{stamp.(soon)}
        DTEND:#{stamp.(soon + 7200)}
        LOCATION:Lich 1438
        DESCRIPTION:Meet in the square (3209357).
        END:VEVENT
        BEGIN:VEVENT
        UID:moot@x
        SUMMARY:[Cysaegir] Moot
        DTSTART:#{stamp.(soon + 3 * 86_400)}
        DTEND:#{stamp.(soon + 3 * 86_400 + 3600)}
        END:VEVENT
        END:VCALENDAR
      ICS
    end
    let(:cal_keys) { suite.settings.keys.grep(/\Acal-|\Aalert-calendar/) }

    before do
      allow(suite).to receive(:msg)
      allow(suite).to receive(:save_settings)
      @saved = suite.settings.select { |k, _| k.start_with?('cal-') }
      suite.settings.delete_if { |k, _| k.start_with?('cal-') }
      suite.settings['cal-carried'] = true
      suite.settings['cal-grouped'] = false
      %w[prime general].each { |k| suite.settings["cal-show-#{k}"] = true }
      (suite::CAL_KEYS - %w[prime general]).each { |k| suite.settings["cal-show-#{k}"] = false }
      events = { 'general' => LodeCalendarEngine.parse_ics(ics.gsub("UID:moot@x\n", "UID:none@x\n").split('BEGIN:VEVENT').first(2).join('BEGIN:VEVENT') + "END:VCALENDAR\n", 'general'),
                 'prime'   => LodeCalendarEngine.parse_ics(ics, 'prime').reject { |e| e.uid == 'night@x' } }
      suite.instance_variable_set(:@cal_events, events)
      suite.instance_variable_set(:@cal_loaded, true)
      suite.instance_variable_set(:@cal_loaded_at, Time.now)
      suite.instance_variable_set(:@cal_model, nil)
      suite.cal_show_view('upcoming')
    end

    after do
      suite.settings.delete_if { |k, _| k.start_with?('cal-') }
      suite.settings.merge!(@saved)
      %i[@cal_events @cal_loaded @cal_loaded_at @cal_model @cal_mine @cal_detail @cal_stack].each { |v| suite.instance_variable_set(v, nil) }
      suite.cal_show_view('upcoming')
    end

    def validate(layers, w = 300, h = 320)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'cal', title: 'CAL', root_props: { bare: true })
      tb.composite(key: 'cal', width: w, height: h, layers: layers)
      tb.build
    end

    def drawn(w = 300, h = 320)
      suite.l6_part_layers('calendar', { calendar: suite.calendar_state(shown) }, spec.art, w, h)
    end

    def keys(layers) = layers.select { |l| l[:kind] == :region }.map { |l| l[:key] }

    it 'shows a highlight added while the calendar is open' do
      saved = suite.settings['saga']
      line = suite.calendar_state(shown)[:lines].find { |x| x[:k] == :event }
      expect(line).not_to have_key(:styles)
      suite.settings['saga'] = { 'highlights' => [{ 'src' => Regexp.escape(line[:title]), 'color' => '#ff0000', 'scope' => 'match' }] }
      again = suite.calendar_state(shown)[:lines].find { |x| x[:k] == :event }
      expect(again[:styles].map(&:first).uniq).to eq(['#ff0000'])
    ensure
      suite.settings['saga'] = saved
      suite.instance_variable_set(:@story_rules, nil)
    end

    it 'starts hidden and costs nothing while hidden' do
      expect(suite.l6_default_on?('calendar')).to be(false)
      expect(suite.calendar_state({ rects: {} })).to be_nil
    end

    it 'repeats a weekly event at its own zone\'s wall time' do
      ev = LodeCalendarEngine.parse_ics(<<~ICS, 'general')
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:w@x
        SUMMARY:Weekly
        DTSTART;TZID=America/New_York:20260105T200000
        DTEND;TZID=America/New_York:20260105T210000
        RRULE:FREQ=WEEKLY;COUNT=3
        END:VEVENT
        END:VCALENDAR
      ICS
      occs = LodeCalendarEngine.occurrences(ev, Time.utc(2026, 1, 1), Time.utc(2026, 2, 1))
      expect(occs.map { |o| o.start.utc.strftime('%m-%d %H:%M') }).to eq(['01-06 01:00', '01-13 01:00', '01-20 01:00'])
    end

    it 'lists the next days, each entry named for its calendar, and builds' do
      layers = drawn
      texts = layers.select { |l| l[:kind] == :label }.map { |l| l[:text] }
      expect(texts).to include('[General] Rogue Guild Night', '[Prime: Cysaegir] Moot')
      expect(keys(layers)).to include('cal_v_week', 'cal_add', 'cal_refresh', a_string_matching(/\Acal_a_\h{12}_n\d+\z/),
                                      a_string_matching(/\Acal_e_\h{12}_n\d+\z/), a_string_matching(/\Acal_h_\h{12}_n\d+\z/),
                                      a_string_matching(/\Acal_d_\d{4}-\d\d-\d\d_n\d+\z/))
      expect { validate(layers) }.not_to raise_error
    end

    it 'builds every view, wide and at its smallest, and one event in full' do
      %w[upcoming week month].each do |v|
        suite.cal_show_view(v)
        expect { validate(drawn) }.not_to raise_error, v
        expect { validate(drawn(150, 90), 150, 90) }.not_to raise_error, v
      end
      suite.cal_show_view('upcoming')
      drawn
      suite.cal_group(true)
      expect(keys(drawn)).to include(a_string_matching(/\Acal_up_(prime|general)_n\d+\z/))
      day = keys(drawn).find { |k| k.start_with?("cal_d_#{soon.getlocal.to_date.iso8601}_n") }
      expect(day).not_to be_nil
      suite.handle_region(day)
      expect(suite.cal_view).to eq('day')
      expect { validate(drawn) }.not_to raise_error
      event = keys(drawn).find { |k| k.start_with?('cal_e_') }
      suite.handle_region(event)
      expect(suite.cal_view).to eq('event')
      layers = drawn
      expect(keys(layers)).to include('cal_back', 'cal_go_1438', 'cal_go_u3209357')
      expect { validate(layers) }.not_to raise_error
      suite.handle_region('cal_back')
      expect(suite.cal_view).to eq('day')
    end

    it 'keeps every click key unique: an event over several days, and two calendars on the same day' do
      long = LodeCalendarEngine.parse_ics(<<~ICS, 'prime')
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:long@x
        SUMMARY:[Prime] The Inquisitor
        DTSTART:#{stamp.(soon)}
        DTEND:#{stamp.(soon + 3 * 86_400)}
        END:VEVENT
        BEGIN:VEVENT
        UID:same@x
        SUMMARY:[Prime] Same day
        DTSTART:#{stamp.(soon + 600)}
        DTEND:#{stamp.(soon + 4200)}
        END:VEVENT
        END:VCALENDAR
      ICS
      suite.cal_events_by['prime'] = long
      unique = lambda do |what|
        suite.instance_variable_set(:@cal_model, nil)
        layers = drawn
        dup = keys(layers).tally.select { |_, n| n > 1 }
        expect(dup).to be_empty, "#{what}: #{dup.inspect}"
        expect { validate(layers) }.not_to raise_error, what
        layers
      end
      suite.cal_show_view('week')
      suite.instance_variable_set(:@cal_anchor, soon.getlocal.to_date) # tomorrow may be next week
      week = unique.('week')
      expect(keys(week).count { |k| k.start_with?("cal_e_#{suite.cal_ref(suite.cal_visible(soon - 1, soon + 1).first)}") }).to be >= 1
      suite.cal_group(true)
      suite.cal_show_view('upcoming')
      unique.('upcoming, by calendar')
      suite.cal_group(false)
      unique.('upcoming')
      # A click on any copy still finds the event.
      suite.cal_show_view('week')
      suite.instance_variable_set(:@cal_anchor, soon.getlocal.to_date) # tomorrow may be next week
      suite.instance_variable_set(:@cal_model, nil)
      copies = keys(drawn).grep(/\Acal_e_/)
      suite.handle_region(copies.last)
      expect(suite.cal_view).to eq('event')

      # And on a whole board page.
      slot = suite.l6_slot
      saved = suite.settings[slot]
      suite.cal_show_view('week')
      suite.instance_variable_set(:@cal_anchor, soon.getlocal.to_date) # tomorrow may be next week
      suite.l6_save('calendar', [400, 100, 300, 320], on: true)
      l6 = suite.l6_view
      expect do
        spec.build(spec.busy_model(l6: l6, styles: suite.style_view, dialog: suite.dialog_view, calendar: suite.calendar_state(l6)))
      end.not_to raise_error
      # The part is drawn from what it was handed: a label the page refuses is refused here.
      long = suite.calendar_state(l6)
      long = long.merge(lines: long[:lines].map { |ln| ln[:title] ? ln.merge(title: 'x' * 9000) : ln })
      expect(long[:lines].any? { |ln| ln[:title] }).to be(true)
      expect do
        spec.build(spec.busy_model(l6: l6, styles: suite.style_view, dialog: suite.dialog_view, calendar: long))
      end.to raise_error(Lich::WebUI::SchemaViolationError)
    ensure
      suite.settings[slot] = saved if slot
    end

    it 'reads the saved calendars again once the zone gems arrive, so skipped dates stay skipped' do
      dir = Dir.mktmpdir('cal')
      allow(suite).to receive(:cal_dir).and_return(dir)
      File.binwrite(File.join(dir, 'general.ics'), <<~ICS)
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:wk@x
        SUMMARY:Weekly
        DTSTART;TZID=America/New_York:20261202T200000
        DTEND;TZID=America/New_York:20261202T210000
        RRULE:FREQ=WEEKLY;COUNT=4
        EXDATE;TZID=America/New_York:20261209T200000
        END:VEVENT
        END:VCALENDAR
      ICS
      engine = LodeCalendarEngine
      cal = suite::CAL_FEEDS.find { |c| c[:key] == 'general' }
      count = -> { engine.occurrences(suite.cal_events_by['general'], Time.utc(2026, 11, 30), Time.utc(2027, 1, 1)).size }
      allow(engine).to receive(:zone).and_return(nil) # no zones: read as UTC
      allow(Time).to receive(:now).and_return(Time.utc(2026, 11, 1))
      suite.cal_events_by['general'] = suite.cal_parse(File.binread(suite.cal_file(cal)), cal)
      allow(engine).to receive(:zone).and_call_original
      expect(count.()).to eq(4) # the skipped date no longer matches
      suite.instance_variable_set(:@cal_zone_thread, Thread.new { :done }.tap(&:join))
      allow(engine).to receive(:zones_again!).and_return(true)
      suite.cal_zones_poll!
      expect(count.()).to eq(3)
    ensure
      FileUtils.rm_rf(dir) if dir
      suite.instance_variable_set(:@cal_zone_state, nil)
    end

    it 'sets an alarm with a click, warns before the start once each, and turns it off again' do
      alarm = keys(drawn).find { |k| k.start_with?('cal_a_') }
      suite.handle_region(alarm)
      expect(suite.cal_alarms.size).to eq(1)
      expect(drawn).to include(a_hash_including(text: suite::CAL_BELL))
      start = suite.cal_alarms.first['start']
      allow(Time).to receive(:now).and_return(Time.at(start - 44 * 60))
      allow(suite).to receive(:alert)
      suite.cal_check_alarms!
      suite.cal_check_alarms!
      expect(suite).to have_received(:msg).with(/\ACALENDAR ALARM: .* starts in 44 minutes/).once
      expect(suite).to have_received(:alert).with('calendar').once
      allow(Time).to receive(:now).and_call_original
      suite.instance_variable_set(:@cal_model, nil)
      suite.handle_region(keys(drawn).find { |k| k.start_with?('cal_a_') && k.sub(/_n\d+\z/, '') == alarm.sub(/_n\d+\z/, '') })
      expect(suite.cal_alarms).to be_empty
    end

    it 'stays quiet for a warning minute that is switched off, and still counts it as passed' do
      suite.handle_region(keys(drawn).find { |k| k.start_with?('cal_a_') })
      start = suite.cal_alarms.first['start']
      suite.settings['cal-warn-45'] = false
      allow(suite).to receive(:alert)
      allow(Time).to receive(:now).and_return(Time.at(start - 59 * 60))
      suite.cal_check_alarms! # the hour's warning, which is on
      allow(Time).to receive(:now).and_return(Time.at(start - 44 * 60))
      suite.cal_check_alarms! # 45 minutes, switched off
      expect(suite).to have_received(:msg).with(/CALENDAR ALARM/).once
      expect(suite).to have_received(:alert).once
      expect(suite.cal_alarms.first['fired']).to include(45, 60)
    end

    it 'does nothing at all while hidden, never loaded and with no alarms' do
      suite.instance_variable_set(:@cal_loaded, nil)
      suite.instance_variable_set(:@cal_part_on, false)
      suite.instance_variable_set(:@cal_tick_at, nil)
      allow(suite).to receive(:cal_alarms).and_return([])
      %i[cal_load! cal_refresh! cal_poll! cal_zones_check!].each { |m| allow(suite).to receive(m) }
      suite.calendar_tick
      %i[cal_load! cal_refresh! cal_poll! cal_zones_check!].each { |m| expect(suite).not_to have_received(m), m.to_s }
    end

    it 'leaves out a date the calendar skips' do
      ev = LodeCalendarEngine.parse_ics(<<~ICS, 'general')
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:skip@x
        SUMMARY:Skipped once
        DTSTART:20260105T200000Z
        DTEND:20260105T210000Z
        RRULE:FREQ=WEEKLY;COUNT=3
        EXDATE:20260112T200000Z
        END:VEVENT
        END:VCALENDAR
      ICS
      occs = LodeCalendarEngine.occurrences(ev, Time.utc(2026, 1, 1), Time.utc(2026, 2, 1))
      expect(occs.map { |o| o.start.utc.strftime('%m-%d') }).to eq(%w[01-05 01-19])
    end

    it 'takes an event off the calendar and brings it back' do
      before = drawn.count { |l| l[:kind] == :region && l[:key].start_with?('cal_e_') }
      suite.handle_region(keys(drawn).find { |k| k.start_with?('cal_h_') })
      expect(drawn.count { |l| l[:kind] == :region && l[:key].start_with?('cal_e_') }).to eq(before - 1)
      suite.cal_command('unhide all')
      expect(drawn.count { |l| l[:kind] == :region && l[:key].start_with?('cal_e_') }).to eq(before)
    end

    it 'adds an event of your own from what is typed, and says what is wrong otherwise' do
      expect(suite.cal_add('weekly fri 8pm-10pm Guild night @ Lich 1438')).to be_nil
      mine = suite.cal_my_list.last
      expect(mine).to include('title' => 'Guild night', 'time' => '20:00', 'minutes' => 120, 'where' => 'Lich 1438', 'repeat' => 'weekly')
      expect(Date.iso8601(mine['date']).wday).to eq(5)
      expect(suite.cal_on?('mine')).to be(true)
      expect(suite.cal_add('someday 8pm Party')).to match(/not a date/)
      expect(suite.cal_add('tomorrow 25pm Party')).to match(/not a time/)
      expect(suite.cal_add_submit('tomorrow', '', 'Party', '', 'once')).to match(/date, a time and a title/)
      expect(suite.cal_add_submit('tomorrow', 'allday', 'Party', 'the square', 'yearly')).to be_nil
      expect(suite.cal_my_list.last).to include('title' => 'Party', 'where' => 'the square', 'repeat' => 'yearly')
      suite.cal_delete(suite.cal_my_list.last['id'])
      expect(suite.cal_my_list.map { |h| h['title'] }).to eq(['Guild night'])
    end

    it 'opens + ADD as a box over the page that builds' do
      suite.handle_region('cal_add')
      box = suite.instance_variable_get(:@quick_box)
      expect(box).to include(cal_add: true)
      expect { spec.build(spec.busy_model(quick_box: box)) }.not_to raise_error
      suite.cal_add_handle([:calendar, :add, 'someday', '8pm', 'Party', '', 'once'])
      expect(suite.instance_variable_get(:@quick_box)[:error]).to match(/not a date/)
      suite.cal_add_handle(%i[calendar cancel])
      expect(suite.instance_variable_get(:@quick_box)).to be_nil
    end

    it 'lets go of a removed event once it is over, from the list and from what is saved' do
      now = Time.now.to_i
      suite.settings['cal-hidden'] = [{ 'key' => 'old|1', 'title' => 'Past', 'start' => now - 7200, 'finish' => now - 3600 },
                                      { 'key' => 'old|2', 'title' => 'No end kept', 'start' => now - 7200 },
                                      { 'key' => 'on|3', 'title' => 'Still on', 'start' => now - 600, 'finish' => now + 600 }]
      expect(suite.cal_hidden.map { |h| h['title'] }).to eq(['Still on'])
      suite.instance_variable_set(:@cal_loaded, false)
      allow(suite).to receive(:cal_dir).and_return(Dir.mktmpdir('cal'))
      suite.cal_load!
      expect(suite.settings['cal-hidden'].map { |h| h['title'] }).to eq(['Still on'])
    end

    it 'finds the room numbers the calendars write, never a year' do
      expect(suite.cal_rooms_in('Lich 1438, then (3209357) or rn 288 (2026)')).to eq(%w[1438 288 u3209357])
    end

    it 'brings over what the calendar panel kept, once' do
      suite.settings.delete('cal-carried')
      old = { 'alarms' => [{ 'key' => 'a|1', 'start' => 1 }], 'hidden' => [], 'grouped' => true, 'calendars' => %w[general mine] }
      stub_const('Lich::Common::Settings', Class.new { def self.current_script_settings(*, **) = {} })
      allow(Lich::Common::Settings).to receive(:current_script_settings) { |_scope, script_name:| script_name == 'calendar_sagapanel' ? old : {} }
      stub_const('Lode::CharSettings', { settings: {} }.tap { |h| h.define_singleton_method(:active_scope) { 'GSIV:Test' } })
      suite.cal_carry_over
      expect(suite.settings['cal-grouped']).to be(true)
      expect(suite.settings['cal-alarms']).to eq(old['alarms'])
      expect(suite.cal_enabled).to eq(%w[general mine])
      suite.settings['cal-grouped'] = false
      suite.cal_carry_over
      expect(suite.settings['cal-grouped']).to be(false)
    end

    it 'draws an event whose title is far longer than a label may be' do
      long = "Fair #{'x' * 2000}"
      suite.instance_variable_set(:@cal_events, { 'general' => LodeCalendarEngine.parse_ics(ics.sub('Rogue Guild Night', long), 'general') })
      %w[upcoming week].each do |view|
        suite.cal_show_view(view)
        suite.instance_variable_set(:@cal_anchor, soon.getlocal.to_date) # tomorrow may be next week
        suite.instance_variable_set(:@cal_model, nil)
        layers = drawn
        labels = layers.select { |l| l[:kind] == :region }.map { |l| l[:label].to_s }
        expect(labels.grep(/Fair xxx/)).not_to be_empty, view
        expect(labels.map(&:length).max).to be <= suite::CAL_TITLE_MAX, view
        expect { validate(layers) }.not_to raise_error, view
      end
      expect(suite.cal_add("tomorrow 8pm #{'y' * 400}")).to match(/title is too long/)
      expect(suite.cal_add("tomorrow 8pm Moot @ #{'z' * 400}")).to match(/place is too long/)
      expect(suite.cal_my_list).to be_empty
    end

    it 'leaves out an event whose repeat rule cannot be followed, names it once, and shows the rest' do
      bad = ics.sub("UID:moot@x\n", "UID:moot@x\nRRULE:FREQ=WEEKLY;UNTIL=zz\n")
      events = suite.cal_parse(bad, suite::CAL_LIST.find { |c| c[:key] == 'general' })
      expect(events.map(&:uid)).to include('moot@x', 'night@x')
      suite.instance_variable_set(:@cal_events, { 'general' => events })
      suite.instance_variable_set(:@cal_model, nil)
      LodeCalendarEngine.unreadable.clear
      suite.instance_variable_set(:@cal_unread_told, nil)
      layers = nil
      expect { layers = drawn }.not_to raise_error
      expect(layers.select { |l| l[:kind] == :region }.map { |l| l[:label].to_s }.grep(/Rogue Guild Night/)).not_to be_empty
      2.times do
        suite.instance_variable_set(:@cal_model, nil)
        drawn
        suite.cal_say_unread
      end
      expect(suite).to have_received(:msg).with(/1 event of the General calendar could not be read and is left out: \[Cysaegir\] Moot/).once
    ensure
      LodeCalendarEngine.unreadable.clear
      suite.instance_variable_set(:@cal_unread_told, nil)
    end

    describe 'downloads' do
      let(:folder) { Dir.mktmpdir('cal-dl') }
      let(:state) { %i[@cal_downloading @cal_thread @cal_arrivals @cal_round @cal_round_at @cal_retries @cal_failing @cal_fresh @cal_errors @cal_updated @cal_arrived @cal_announce] }
      let(:feed_of) { ->(url) { suite::CAL_FEEDS.find { |c| url.include?(c[:id]) } } }

      before do
        allow(suite).to receive(:cal_dir).and_return(folder)
        state.each { |v| suite.instance_variable_set(v, nil) }
      end

      after do
        suite.instance_variable_get(:@cal_thread)&.kill
        state.each { |v| suite.instance_variable_set(v, nil) }
        FileUtils.rm_rf(folder)
      end

      def round!
        suite.cal_refresh!
        suite.instance_variable_get(:@cal_thread).join(10)
        suite.cal_poll!
      end

      it 'downloads again after LODE was stopped in the middle of a download or of the gem install' do
        gate = Queue.new
        allow(suite).to receive(:cal_get) { gate.pop && ics }
        allow(suite).to receive(:stop_story)
        suite.instance_variable_set(:@cal_loaded_at, nil)
        suite.cal_refresh!
        suite.instance_variable_set(:@cal_zone_checked, true)
        suite.instance_variable_set(:@cal_zone_state, :installing)
        expect(suite.cal_stale?).to be(false) # under way
        suite.stop_commands # LODE stops: its threads die with it
        expect(suite.instance_variable_get(:@cal_downloading)).to be(false)
        expect(suite.instance_variable_get(:@cal_zone_checked)).to be_nil
        expect(suite.cal_zone_note).to be_nil
        expect(suite.cal_stale?).to be(true)
        allow(suite).to receive(:cal_get).and_return(ics)
        round!
        expect(suite.instance_variable_get(:@cal_downloading)).to be(false)
        expect(suite.instance_variable_get(:@cal_updated)).to eq(suite::CAL_FEEDS.size)
        expect(suite.cal_stale?).to be(false)
      end

      it 'tries a calendar that keeps failing again on its own, later each time, and names it once' do
        asked = Hash.new(0)
        down = suite::CAL_FEEDS.first
        failing = true
        allow(suite).to receive(:cal_get) do |url|
          cal = feed_of.(url)
          asked[cal[:key]] += 1
          raise 'HTTP 404' if failing && cal == down

          ics
        end
        suite.instance_variable_set(:@cal_loaded_at, nil)
        round!
        expect(asked.values).to eq([1] * suite::CAL_FEEDS.size)
        now = Time.now
        expect(suite.cal_due_feeds(now + suite::CAL_RETRY - 30)).to be_empty
        expect(suite.cal_due_feeds(now + suite::CAL_RETRY + 30)).to eq([down])
        3.times do # its wait is over, three times
          suite.cal_retries[down[:key]][0] = Time.now - 1
          round!
        end
        expect(asked[down[:key]]).to eq(4)
        expect(asked.values_at(*(suite::CAL_FEEDS - [down]).map { |c| c[:key] })).to all(eq(1))
        expect(suite.cal_retries[down[:key]][1]).to eq(4)
        expect(suite.cal_retries[down[:key]][0]).to be_within(30).of(Time.now + 8 * suite::CAL_RETRY)
        expect((1..12).map { |n| suite.cal_retry_wait(n) }.max).to eq(suite::CAL_REFRESH)
        expect(suite).to have_received(:msg).with(/could not update the #{down[:name]} \(HTTP 404\) calendar/).once
        # Every calendar again once the last round of all is six hours old.
        expect(suite.cal_due_feeds(Time.now + suite::CAL_REFRESH + 60)).to eq(suite::CAL_FEEDS)
        failing = false
        suite.cal_retries[down[:key]][0] = Time.now - 1
        round!
        expect(suite.cal_retries).to be_empty
        expect(suite).to have_received(:msg).with(/the #{down[:name]} calendar is up to date again/).once
      end

      it 'shows a calendar that downloaded even when its copy could not be saved' do
        allow(suite).to receive(:cal_get).and_return(ics)
        allow(suite).to receive(:cal_save_feed).and_raise(Errno::EACCES)
        suite.instance_variable_set(:@cal_events, {})
        suite.instance_variable_set(:@cal_loaded_at, nil)
        round!
        expect(suite.cal_events_by.keys.sort).to eq(suite::CAL_FEEDS.map { |c| c[:key] }.sort)
        expect(suite.cal_retries).to be_empty
      end
    end

    describe 'an alarm on an event whose repeat rule cannot be followed' do
      let(:engine) { ::LodeCalendarEngine }
      let(:weekly) { ics.sub("UID:night@x\n", "UID:night@x\nRRULE:FREQ=WEEKLY\n") }
      let(:read) { ->(text) { engine.parse_ics(text, 'general') } }
      let(:good) { read.(weekly) }

      before do
        occ = engine.occurrences(good, Time.now, Time.now + 3 * 86_400).find { |o| o.event.uid == 'night@x' }
        suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ)]
      end

      after { engine.unreadable.clear }

      %w[UNTIL=zz WKST=XX].each do |fault|
        it "stays when the calendar comes back with #{fault}, and when the rule is put right" do
          bad = read.(weekly.sub('FREQ=WEEKLY', "FREQ=WEEKLY;#{fault}"))
          expect { engine.expand(bad.find(&:rrule), Time.now, Time.now + 86_400, {}) }.to raise_error(StandardError)
          before_read = suite.cal_alarms.dup
          suite.cal_reconcile_alarms!('general', good, bad)
          expect(suite.cal_alarms).to eq(before_read)
          suite.cal_reconcile_alarms!('general', bad, good)
          expect(suite.cal_alarms).to eq(before_read)
          expect(suite).not_to have_received(:msg).with(/no longer in the schedule|moved to/)
        end
      end

      it 'still goes when the event is taken off the calendar, also after a read that failed' do
        bad = read.(weekly.sub('FREQ=WEEKLY', 'FREQ=WEEKLY;UNTIL=zz'))
        suite.cal_reconcile_alarms!('general', good, bad)
        suite.cal_reconcile_alarms!('general', bad, good)
        suite.cal_reconcile_alarms!('general', good, good.reject { |e| e.uid == 'night@x' })
        expect(suite.cal_alarms).to be_empty
        expect(suite).to have_received(:msg).with(/Rogue Guild Night is no longer in the schedule\. Its alarm is off\./).once
      end
    end

    describe 'alarms and the time zone gems' do
      let(:engine) { ::LodeCalendarEngine }
      let(:general) { suite.instance_variable_get(:@cal_events)['general'] }
      # The same calendar as a Ruby without zones reads it: five hours off.
      let(:as_utc) { engine.parse_ics(ics.gsub(stamp.(soon), stamp.(soon - 5 * 3600)).gsub(stamp.(soon + 7200), stamp.(soon - 5 * 3600 + 7200)), 'general').first(1) }
      let(:occ_of) { ->(events) { engine.occurrences(events, Time.now, Time.now + 10 * 86_400).first } }

      after { engine.instance_variable_set(:@zoneless, nil) }

      it 'keeps the alarms you had when LODE starts without the gems' do
        suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ_of.(general))]
        engine.instance_variable_set(:@zoneless, true)
        suite.cal_reconcile_alarms!('general', as_utc, as_utc)
        expect(suite.cal_alarms.map { |a| a['start'] }).to eq([soon.to_i])
        expect(suite).not_to have_received(:msg).with(/no longer in the schedule|moved to/)
      end

      it 'keeps an alarm set while the times were in UTC, at its event\'s real time once the gems are there' do
        engine.instance_variable_set(:@zoneless, true)
        record = suite.cal_alarm_record(occ_of.(as_utc))
        expect(record).to include('utc' => true, 'start' => soon.to_i - 5 * 3600)
        suite.settings['cal-alarms'] = [record]
        engine.instance_variable_set(:@zoneless, nil)
        suite.cal_reconcile_alarms!('general', as_utc, general)
        expect(suite.cal_alarms.size).to eq(1)
        expect(suite.cal_alarms.first).to include('start' => soon.to_i, 'title' => '[General] Rogue Guild Night')
        expect(suite.cal_alarms.first).not_to have_key('utc')
        expect(suite).not_to have_received(:msg).with(/no longer in the schedule|moved to/)
      end

      it 'warns again at the real time when the warnings were given at the UTC time' do
        real = soon
        engine.instance_variable_set(:@zoneless, true)
        suite.settings['cal-alarms'] = [suite.cal_alarm_record(occ_of.(as_utc))]
        allow(Time).to receive(:now).and_return(real - 5 * 3600 - 20 * 60)
        suite.cal_check_alarms!
        expect(suite).to have_received(:msg).with(/Rogue Guild Night/).once
        expect(suite.cal_alarms.first['fired']).to eq([60, 45, 30])
        engine.instance_variable_set(:@zoneless, nil)
        suite.cal_reconcile_alarms!('general', as_utc, general)
        expect(suite.cal_alarms.first).to include('start' => real.to_i, 'fired' => [])
        allow(Time).to receive(:now).and_return(real - 20 * 60)
        suite.cal_check_alarms!
        expect(suite).to have_received(:msg).with(/Rogue Guild Night/).twice
      end

      it 'keeps the warnings given for an event that really is at the time it was read at' do
        engine.instance_variable_set(:@zoneless, true)
        record = suite.cal_alarm_record(occ_of.(as_utc)).merge('fired' => [60, 45])
        suite.settings['cal-alarms'] = [record]
        engine.instance_variable_set(:@zoneless, nil)
        suite.cal_reconcile_alarms!('general', as_utc, as_utc)
        expect(suite.cal_alarms.first).to include('start' => soon.to_i - 5 * 3600, 'fired' => [60, 45])
        expect(suite.cal_alarms.first).not_to have_key('utc')
      end

      it 'looks for the time zones before it matches alarms to the saved calendars' do
        suite.instance_variable_set(:@cal_tick_at, nil)
        order = []
        %i[cal_zones_check! cal_load! cal_zones_poll! cal_poll! cal_check_alarms!].each { |m| allow(suite).to receive(m) { order << m } }
        allow(suite).to receive(:cal_stale?).and_return(false)
        suite.calendar_tick
        expect(order.first(2)).to eq(%i[cal_zones_check! cal_load!])
      end
    end

    it 'answers *lode calendar and *lode cal, and leaves other words alone' do
      events = []
      suite.instance_variable_set(:@disarm_events, events)
      suite.lode_command('*lode cal week')
      suite.lode_command('*lode calendar')
      expect(events).to eq([[:calendar, :command, 'week'], [:calendar, :command, '']])
      expect('*lode cast').not_to match(suite::CAL_CMD)
      suite.cal_command('month')
      expect(suite.cal_view).to eq('month')
      suite.cal_command('bogus')
      expect(suite).to have_received(:msg).with(/'bogus' is not a calendar word/)
    ensure
      suite.instance_variable_set(:@disarm_events, nil)
    end
  end

  describe 'the BIGSHOT part' do
    let(:dir) { Dir.mktmpdir('bigshot_profiles') }
    let(:shown) { { rects: { 'bigshot' => [0, 0, 260, 240] } } }

    before do
      stub_const('UserVars', LichStub::UserVars)
      LichStub::UserVars.reset!
      LichStub::UserVars.op = { 'profile_current' => 'DeadPits', 'hunting_room_id' => '200' }
      File.write(File.join(dir, 'Kresh Warrens.yaml'), { 'hunting_room_id' => '100' }.to_yaml)
      File.write(File.join(dir, 'DeadPits.yaml'), { 'hunting_room_id' => '200' }.to_yaml)
      allow(suite).to receive(:bigshot_dir).and_return(dir)
      allow(suite).to receive(:msg)
      suite.instance_variable_set(:@bigshot_profiles, nil)
    end

    after { FileUtils.rm_rf(dir) }

    def wait_idle
      100.times { break unless suite.instance_variable_get(:@bigshot_busy); sleep 0.01 }
    end

    def validate(layers)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'bs', title: 'BS', root_props: { bare: true })
      tb.composite(key: 'bs', width: 260, height: 240, layers: layers)
      tb.build
    end

    it 'starts hidden and costs nothing while hidden' do
      expect(suite.l6_default_on?('bigshot')).to be(false)
      expect(suite.bigshot_state({ rects: {} })).to be_nil
    end

    it 'lists the profiles, the one in use lit, and builds' do
      allow(suite).to receive(:bigshot_scripts).and_return([nil, nil])
      s = suite.bigshot_state(shown)
      expect(s[:profiles]).to eq(['DeadPits', 'Kresh Warrens'])
      layers = suite.l6_part_layers('bigshot', { bigshot: s }, spec.art, 260, 240)
      keys = layers.select { |l| l[:kind] == :region }.map { |l| l[:key] }
      expect(keys).to eq(%w[bgs_hunt bgs_setup bgs_p_0 bgs_p_1])
      expect { validate(layers) }.not_to raise_error
    end

    it 'loads a profile whose name has spaces' do
      allow(suite).to receive(:bigshot_scripts).and_return([nil, nil])
      suite.bigshot_state(shown)
      suite.handle_region('bgs_p_1')
      wait_idle
      expect(LichStub::UserVars.op).to include('profile_current' => 'Kresh Warrens', 'hunting_room_id' => '100')
    end

    it 'restarts a hunting bigshot with the profile picked, as it was started' do
      hunt = double('bigshot', name: 'bigshot', vars: ['bounty', 'bounty'])
      allow(suite).to receive(:bigshot_scripts).and_return([hunt, nil])
      allow(suite).to receive(:bigshot_stop)
      allow(suite).to receive(:bigshot_start)
      suite.bigshot_state(shown)
      suite.handle_region('bgs_p_1')
      wait_idle
      expect(suite).to have_received(:bigshot_stop)
      expect(suite).to have_received(:bigshot_start).with(['bounty'])
      expect(LichStub::UserVars.op['profile_current']).to eq('Kresh Warrens')
    end

    it 'reports a refused profile restart and clears the busy state' do
      hunt = double('stopping bigshot', name: 'bigshot', vars: ['bounty', 'bounty'])
      stub_const('Script', LichStub::Script)
      allow(Script).to receive(:running).and_return([hunt], [hunt], [hunt], [])
      allow(hunt).to receive(:kill)
      allow(hunt).to receive(:join).with(suite::BIGSHOT_STOP_WAIT).and_return(nil)
      allow(suite).to receive(:start_script).with('bigshot', ['bounty']).and_return(nil)

      suite.bigshot_state(shown)
      suite.handle_region('bgs_p_1').value

      expect(hunt).to have_received(:join).with(suite::BIGSHOT_STOP_WAIT)
      expect(suite).to have_received(:start_script).with('bigshot', ['bounty'])
      expect(suite).to have_received(:msg).with(/Bigshot did not start.*press HUNT again/).once
      expect(suite.bigshot_state(shown)[:busy]).to be_nil
    end

    it 'dims SETUP while hunting and answers a click without starting setup' do
      allow(suite).to receive(:bigshot_scripts).and_return([double('hunting bigshot'), nil])
      allow(suite).to receive(:start_script)

      state = suite.bigshot_state(shown)
      layers = suite.l6_part_layers('bigshot', { bigshot: state }, spec.art, 260, 240)
      suite.handle_region('bgs_setup')

      expect { validate(layers) }.not_to raise_error
      expect(layers).to include(a_hash_including(text: 'SETUP', foreground: suite.rgb(150, 158, 172, 0.6)))
      expect(layers).to include(a_hash_including(key: 'bgs_setup', label: 'SETUP: Stop hunting first.', activates: true))
      expect(suite).to have_received(:msg).with('Stop hunting first.').once
      expect(suite).not_to have_received(:start_script)
    end

    it 'leaves the settings alone while bigshot\'s setup window is open' do
      allow(suite).to receive(:bigshot_scripts).and_return([nil, double('setup')])
      suite.bigshot_state(shown)
      suite.handle_region('bgs_p_1')
      wait_idle
      expect(LichStub::UserVars.op['profile_current']).to eq('DeadPits')
    end
  end

  describe 'paper dolls' do
    it 'centres each figure in its part' do
      %w[outline robed custom human_m elf_f].each do |kind|
        d = suite.doll_def(kind)
        width = (d[:box][2] - d[:box][0]) * suite.doll_scale(kind)
        left = suite.doll_left(kind)
        expect((suite::DOLL_AREA_W - width - (2 * left)).abs).to be <= 1.0, kind
      end
    end

    it 'has a painted body for every race, the size its points were measured on' do
      art = suite::LOOKS_ART
      expect(suite.race_dolls?).to be(true)
      expect(Dir.children(File.join(art, 'bodies')).sort).to eq(suite::RACE_BOXES.keys.map { |k| "#{k}.png" }.sort)
      suite::RACE_DOLLS.each do |key, d|
        w, h, dots, colors = LodeLookDoll.read_png(File.join(art, 'bodies', "#{key}.png"))
        expect([w, h]).to eq(d[:size]), key
        d[:points].each { |part, (x, y)| expect(colors[dots.getbyte((y * w) + x)].last).to be > 200, "#{key} #{part}" }
      end
    end

    it 'has a picture for every hair and beard PROFILE can name, and a use for every picture' do
      hair = LodeLookDoll::Hair
      art = JSON.parse(File.read(File.join(suite::LOOKS_ART, 'looks.json')))
      pictures = ->(folder) { Dir.children(File.join(suite::LOOKS_ART, folder)).map { |n| n.delete_suffix('.png') } }
      parts = hair::COLORED.map { |_, k, *| k }.uniq
      named = [hair::CUTS, hair::OWN_CUTS].flat_map { |t| t.map { |_, (k, _)| k } } + [hair::TEXTURES, hair::OWN_TEXTURES, hair::QUIRKS, hair::OWN_QUIRKS].flat_map { |t| t.map(&:last) }
      expect((named + parts + hair::ON_SHORT.values.flatten + hair::ON_LONG.values.compact).uniq).to match_array(art['hair'].keys)
      expect(pictures.('hair')).to match_array(art['hair'].keys + art['pieces'].keys)
      expect(pictures.('accents')).to match_array(parts + ['q_long_ear_tufts'])
      expect(LodeLookDoll::Looks::BEARDS.map { |_, k| "b_#{k}" }).to match_array(art['pieces'].keys)
      expect([hair::CUTS, hair::OWN_CUTS].flat_map { |t| t.map { |_, (_, length)| length } } - hair::LENGTHS.keys).to be_empty
      art['hair'].each { |k, m| expect(LodeLookDoll.read_png(File.join(suite::LOOKS_ART, 'hair', "#{k}.png")).first(2)).to eq(m['size']), k }
    end

    describe 'the hair PROFILE tells of' do
      def hair_of(text) = LodeLookDoll::Looks.read([text])

      it 'knows each quirk by the words of the shops, for him and for her' do
        LodeLookDoll::Hair::QUIRKS.each do |words, key|
          %w[his her].each do |whose|
            look = hair_of("She has black hair #{words.gsub('their', whose)}.")
            expect(key == 'q_long_ear_tufts' ? look[:tufts] : look[:hair]).to eq(key == 'q_long_ear_tufts' || key), words
          end
        end
      end

      it 'knows each cut and texture' do
        LodeLookDoll::Hair::CUTS.each { |words, (key, length)| expect(hair_of("He has #{words}, black hair.")).to eq(color: [34, 30, 30], hair: key, length: length), words }
        plain = LodeLookDoll::Hair::TEXTURES.reject { |_, key| LodeLookDoll::Hair::COLOR_TEXTURES.include?(key) }
        plain.each { |words, key| expect(hair_of("He has #{words} black hair.")[:hair]).to eq(key), words }
        expect(hair_of('He has a shaven head of black hair.')).to include(hair: 'c_shaven_head', color: [34, 30, 30])
        expect(hair_of('He has a bald head.')).to eq(hair: nil)
      end

      it 'puts the cut, the texture and the quirk together' do
        expect(hair_of('She has waist length, straight black hair.')).to include(hair: 't_straight', length: 'waist')
        expect(hair_of('She has short, curly black hair.')).to include(hair: 'c_curly_short')
        expect(hair_of('He has tonsured, wavy grey hair.')).to include(hair: 'c_tonsured')
        expect(hair_of('She has very long, silky black hair worn in a single braid.')).to include(hair: 'q_single_braid', length: 'verylong')
        expect(hair_of('She has long, silky black hair with thick side-swept bangs.')).to include(hair: 'q_thick_side_bangs', under: 't_silky')
      end

      it 'reads the colored parts, each in its own color' do
        look = hair_of('He has short, crimson-tipped ocean blue hair with a stripe of longer spiky hair down the center of his head.')
        expect(look).to include(hair: 'q_central_spiked_ridge', color: [40, 96, 150], parts: [['t_crimson_tipped', [176, 24, 36]]])
        expect(hair_of('He has cropped, peppered brown hair with grey at the temples.')[:parts].map(&:first)).to eq(%w[t_peppered q_grey_temples])
        expect(hair_of('She has long, black hair with purple tips.')[:parts]).to eq([['q_white_blonde_tips', [110, 60, 150]]])
      end

      it 'makes something of words of one\'s own, and is not taken in by hats, hairpins and ears' do
        expect(hair_of('She has ankle-length, warm chestnut hair swept up into a spiralling bun secured with hairsticks.')).to include(hair: 'q_bun', length: 'ankle')
        expect(hair_of('She has long, silky black hair smoothed back beneath a braided circlet.')).to include(hair: 'q_swept_back_temples')
        expect(hair_of('He has a flat nose and a tuft of hair escaping each of his ears. He has long, black hair.')).to include(hair: 'c_long')
        expect(hair_of('He has a bloodstone hair pin.')).to eq({})
      end
    end

    it 'draws hair as long as PROFILE says, on every race, with the eyes free' do
      ends = ->(doll, length) { LodeLookDoll::Hair::CUTS.values.find { |_, l| l == length }.then { |key, _| LodeLookDoll.hair_stretch(key, LodeLookDoll.meta(suite::LOOKS_ART)['hair'][key], doll, 480, length, 1.0) } }
      LodeLookDoll.meta(suite::LOOKS_ART)['dolls'].each_value { |doll| expect(%w[chin shoulder waist ankle].map { |l| ends.(doll, l) }).to all(be_between(0.5, 2.7)) }
      pic = LodeLookDoll::Pic.new(1, 4, 'abcd', 'efgh')
      expect(LodeLookDoll.longer(pic, 2, 2).to_a).to eq([1, 6, 'abccdd', 'efgghh'])
      expect(LodeLookDoll.longer(pic, 2, 0.5).to_a).to eq([1, 3, 'abd', 'efh'])
    end

    it 'colors a streak in its own color, and leaves the rest of the hair' do
      look = { hair: 'q_white_streak', color: [200, 30, 30], length: 'long' }
      shot = lambda do |extra|
        doll = LodeLookDoll.draw(suite::LOOKS_ART, 'human_f', look.merge(extra))
        Zlib::Inflate.inflate(suite::Pictures.chunks(doll[:png]).assoc('IDAT').last).bytes.each_slice((doll[:size][0] * 4) + 1).flat_map { |row| row[1..].each_slice(4).to_a }
      end
      plain = shot.({})
      streak = shot.({ parts: [['q_white_streak', [40, 60, 240]]] })
      changed = plain.zip(streak).reject { |a, b| a == b }
      expect(changed.size).to be_between(100, plain.count { |p| p.last.positive? } / 5)
      expect(changed.count { |_, (r, _, b, _)| b > r }).to be > changed.size / 2
    end

    it 'colors the skin and the clothes, and leaves the face, the ink and the wings alone' do
      skin = [150, 96, 62]
      blue = [40, 80, 160]
      color = ->(rgb, face: false, clothes: blue) { LodeLookDoll.body_color(rgb, skin, clothes, face) }
      expect(color.([244, 170, 112])).to eq(LodeLookDoll.tint(skin, LodeLookDoll.light([244, 170, 112]) / 190.0))
      expect(color.([248, 230, 222])).to eq(LodeLookDoll.tint(blue, LodeLookDoll.light([248, 230, 222]) / 236.0)) # a cream white is cloth
      expect(color.([240, 240, 240], face: true)).to eq([240, 240, 240])
      expect(color.([240, 240, 240], clothes: nil)).to eq([240, 240, 240])
      expect(color.([9, 9, 9])).to eq([9, 9, 9])
      expect(color.([80, 130, 128])).to eq([80, 130, 128])
    end

    it 'draws a doll in color and in grays' do
      look = { hair: 't_curly', length: 'long', color: [176, 50, 34], beard: 'bushy' }
      color, gray = [false, true].map { |bw| LodeLookDoll.draw(suite::LOOKS_ART, 'dwarf_m', look, bw: bw, clothes: [40, 80, 160]) }
      expect(color[:size]).to eq(gray[:size])
      pixels = ->(doll) { suite::Pictures.chunks(doll[:png]).assoc('IDAT').last.then { |z| Zlib::Inflate.inflate(z) } }
      row = (gray[:size][0] * 4) + 1
      grays = pixels.(gray).byteslice(row * 200, row)[1..].bytes.each_slice(4)
      expect(grays.all? { |r, g, b, _| r == g && g == b }).to be(true)
      expect(pixels.(color)).not_to eq(pixels.(gray))
    end

    it 'makes both dolls of your race, yours with your hair, and again in clothes of another color' do
      Dir.mktmpdir('lode-looks') do |dir|
        allow(suite).to receive_messages(character_race: 'Elf', character_gender: 'female', settings: { 'styles' => nil })
        allow(Lich::Util).to receive(:quiet_command_xml).and_return(['She has long, straight black hair.'])
        suite.instance_variable_set(:@looks_dir, dir)
        suite.load_looks
        first = suite.instance_variable_get(:@look)
        expect(first.keys).to contain_exactly('elf_m', 'elf_f')
        expect(suite.looks_due?).to be_falsey
        src = { race_dolls: true, prefix: '/data/', pics: '/pics/' }
        kind = suite.doll_kind({ doll: 'auto', gender: 'female', race: 'Elf', look: first, icon_color: 'bw' }, src)
        expect(kind).to eq(first['elf_f'][:bw])
        expect(File.file?(File.join(dir, suite.doll_src(kind, src).delete_prefix('/data/')))).to be(true)
        expect(suite.doll_src(suite.doll_kind({ doll: 'auto', gender: 'male', race: 'Elf' }, src), src)).to eq('/pics/looks/bodies/elf_m.png')
        suite.settings['styles'] = { 'doll' => { 'clothes' => '#2850a0' } }
        expect(suite.looks_due?).to be(true)
        suite.load_looks
        expect(suite.instance_variable_get(:@look)['elf_f']).not_to eq(first['elf_f'])
        expect(Lich::Util).to have_received(:quiet_command_xml).once
      end
    ensure
      %i[@looks_dir @look @looks_read @looks_clothes].each { |v| suite.instance_variable_set(v, nil) }
    end

    it 'waits for your race, and draws again once your gender is known' do
      Dir.mktmpdir('lode-looks') do |dir|
        known = { race: nil, gender: 'male' }
        allow(suite).to receive(:character_race) { known[:race] }
        allow(suite).to receive(:character_gender) { known[:gender] }
        allow(suite).to receive(:settings).and_return({ 'styles' => nil })
        allow(Lich::Util).to receive(:quiet_command_xml).and_return(['She has long, straight black hair.'])
        suite.instance_variable_set(:@looks_dir, dir)
        suite.instance_variable_set(:@looks_wanted, true)
        expect(suite.looks_due?).to be(false) # and still wanted
        known[:race] = 'Elf'
        expect(suite.looks_due?).to be(true)
        suite.load_looks
        suite.instance_variable_set(:@looks_wanted, false)
        expect(suite.looks_due?).to be(false)
        plain = suite.instance_variable_get(:@look)['elf_f']
        known[:gender] = 'female'
        expect(suite.looks_due?).to be(true)
        suite.load_looks
        expect(suite.looks_due?).to be(false)
        expect(suite.instance_variable_get(:@look)['elf_f']).not_to eq(plain)
      end
    ensure
      %i[@looks_dir @look @looks_read @looks_clothes @looks_gender @looks_wanted].each { |v| suite.instance_variable_set(v, nil) }
    end

    it 'gives a mustache and beard both' do
      read = ->(words) { LodeLookDoll::Looks.read(["He has a shaven head and #{words}."]).values_at(:beard, :beard_color) }
      expect(read.('a thick mustache and beard')[0]).to eq('bushy')
      expect(read.('a thin black mustache and beard')).to eq(['bushy', LodeLookDoll::Looks::HAIR['black']])
      expect(read.('a mustache and a long, braided beard')[0]).to eq('braided')
      expect(read.('a neat moustache and beard')[0]).to eq('bushy')
      expect(read.('a waxed mustache')[0]).to eq('mustache')
      expect(read.('a long beard and mustache')[0]).to eq('long')
    end

    it 'picks the clothes color in Text Style, and keeps it when the text style goes' do
      allow(suite).to receive_messages(style_choices: [%w[doll Doll]], save_settings: nil)
      suite.settings['styles'] = nil
      suite.dialog_handle([:dialog, :clothes_open, 'doll'])
      expect(suite.instance_variable_get(:@dialog)[:target]).to eq('clothes')
      suite.style_pick('#2850a0')
      expect(suite.doll_clothes).to eq('#2850a0')
      expect { spec.build(spec.busy_model(dialog: suite.dialog_view)) }.not_to raise_error
      suite.style_reset
      expect(suite.doll_clothes).to eq('#2850a0')
      suite.style_pick(nil)
      expect(suite.doll_clothes).to be_nil
    ensure
      suite.instance_variable_set(:@dialog, nil)
    end

    it 'keeps high hair inside the part, and BACK clear of the hands' do
      Dir.mktmpdir('lode-hair') do |dir|
        %w[burghal_gnome_m elf_f dwarf_m].product(%w[q_central_spiked_ridge q_bun q_wild_tangles q_tall_crown_spikes q_loose_corkscrew_updo q_banded_ponytail]).each do |doll, hair|
          kind = suite.make_look(dir, doll, { hair: hair }, nil)[:color]
          d = suite.doll_def(kind)
          expect(suite.doll_top(kind) - ((d[:box][1] - d[:top]) * suite.doll_scale(kind))).to be >= 0, "#{doll} #{hair}"
          body = suite.doll_body(kind)
          (_, bx, by), (_, hx, hy) = body.values_at('back', 'rightHand')
          expect(Math.hypot(bx - hx, by - hy)).to be > suite::BADGE_PX, "#{doll} #{hair}"
        end
      end
    end

    it 'offers every doll there is' do
      expect(suite.doll_choice('auto')).to eq('auto')
      expect(suite::DOLL_CHOICES).to include('male', 'female', 'outline', 'robed', 'custom', 'figure')
    end
  end

  describe 'a character who used UberSuite' do
    let(:dir) { Dir.mktmpdir('lode_carry_spec') }
    let(:from) { File.join(dir, 'ubersuite_webui') }
    let(:to) { File.join(dir, 'lode') }

    before { allow(suite).to receive(:msg) }
    after { FileUtils.rm_rf(dir) }

    def put(path, text = 'x')
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, text)
    end

    it 'starts from a copy of the settings saved under the old name' do
      saved = { 'design' => 'l6', 'macros' => { 'F1' => 'look' } }
      store = double('Settings')
      stub_const('Lich::Common::Settings', store)
      expect(store).to receive(:get_scoped_setting).with('GSIV:Tester', :settings, script_name: 'ubersuite_webui_frontend').and_return(saved)
      allow(Lode::CharSettings).to receive(:active_scope).and_return('GSIV:Tester')
      got = suite.ubersuite_settings
      expect(got).to eq(saved)
      got['macros']['F1'] = 'changed'
      expect(saved['macros']['F1']).to eq('look')
    end

    it 'starts with the defaults when there are none, or they cannot be read' do
      store = double('Settings')
      stub_const('Lich::Common::Settings', store)
      allow(Lode::CharSettings).to receive(:active_scope).and_return('GSIV:Tester')
      allow(store).to receive(:get_scoped_setting).and_return(nil)
      expect(suite.ubersuite_settings).to eq({})
      allow(store).to receive(:get_scoped_setting).and_raise(TypeError)
      expect(suite.ubersuite_settings).to eq({})
      expect(suite).to have_received(:msg).with(/could not be read/)
    end

    it 'copies the art and verbs once, keeps what is there and leaves the old folder alone' do
      %w[neon/a.png lich/b.png verbs.json connector.rb reconnect.rb reconnect-Tester.json mapcache/m.png].each { |f| put(File.join(from, f), f) }
      put(File.join(to, 'verbs.json'), 'mine')
      before = Dir.glob('**/*', base: from).sort
      expect(suite.bring_files_along(from, to)).to eq(2)
      expect(Dir.children(to)).to contain_exactly('neon', 'lich', 'verbs.json', 'from-ubersuite.txt')
      expect(File.binread(File.join(to, 'neon', 'a.png'))).to eq('neon/a.png')
      expect(File.binread(File.join(to, 'verbs.json'))).to eq('mine')
      expect(Dir.glob('**/*', base: from).sort).to eq(before)
      FileUtils.rm_rf(File.join(to, 'neon')) # taken out by the player
      expect(suite.bring_files_along(from, to)).to eq(0)
      expect(File.exist?(File.join(to, 'neon'))).to be(false)
    end

    it 'takes nothing half copied for a whole pack, and tries again next time' do
      put(File.join(from, 'neon', 'a.png'))
      allow(FileUtils).to receive(:cp_r).and_wrap_original do |copy, *args|
        copy.call(*args)
        raise Errno::ENOSPC
      end
      expect(suite.bring_files_along(from, to)).to eq(0)
      expect(Dir.children(to)).to be_empty
      RSpec::Mocks.space.proxy_for(FileUtils).reset
      expect(suite.bring_files_along(from, to)).to eq(1)
      expect(File.exist?(File.join(to, 'neon', 'a.png'))).to be(true)
    end

    it 'does nothing for a player who never had it' do
      expect(suite.bring_files_along(from, to)).to eq(0)
      expect(File.exist?(to)).to be(false)
    end
  end

  describe 'a second copy of the script' do
    let(:me) { double(name: 'lode') }

    it 'uses the running copy\'s files, and a fresh start loads its own' do
      stub_const('Script', double(current: me, running: [me, double(name: 'go2')]))
      expect(LodeFiles.in_use?).to be(false)
      stub_const('Script', double(current: me, running: [me, double(name: 'lode')]))
      expect(LodeFiles.in_use?).to be(true)
      expect(LodeSpec::SOURCE).to match(/^unless defined\?\(LodeFiles\) && LodeFiles\.in_use\?\n  load .*\n  LodeFiles\.load_all\nend$/)
    end
  end

  describe 'loading while an update comes in' do
    around do |example|
      Dir.mktmpdir('lode-load') do |dir|
        @dir = dir
        $lode_spec_loads = 0
        example.run
      end
    ensure
      $lode_spec_loads = nil
    end

    # A version's file list, as its load.rb has it.
    def list!(*names)
      File.write(File.join(@dir, 'load.rb'), "module LodeFiles\n  ORDER = %w[#{names.join(' ')}].freeze\nend\n")
    end

    # A file that notes its own name when loaded, then runs +extra+.
    def noting!(name, extra = '')
      File.write(File.join(@dir, "#{name}.rb"), "($lode_spec_names ||= []) << #{name.inspect}\n#{extra}\n")
    end

    # What an update does, as code for a file to run the first time it loads:
    # the new list, the new file, the dropped file gone, then the manifest.
    def update_once(adds:, drops:, list:)
      <<~RUBY
        unless $lode_spec_updated
          $lode_spec_updated = true
          File.write(#{File.join(@dir, 'load.rb').inspect}, "module LodeFiles\\n  ORDER = %w[#{list.join(' ')}].freeze\\nend\\n")
          File.write(#{File.join(@dir, "#{adds}.rb").inspect}, "$lode_spec_names << %q(#{adds})\\n")
          File.delete(#{File.join(@dir, "#{drops}.rb").inspect})
          File.write(#{manifest.inspect}, '{}')
        end
      RUBY
    end

    before do
      list!('one')
      File.write(File.join(@dir, 'one.rb'), "$lode_spec_loads += 1\n")
    end

    after do
      $lode_spec_names = nil
      $lode_spec_updated = nil
    end

    let(:mark) { File.join(@dir, '.installing') }
    let(:manifest) { File.join(@dir, '.install-manifest.json') }

    it 'loads once when nothing is being installed' do
      File.write(manifest, '{}')
      LodeFiles.load_all(@dir)
      expect($lode_spec_loads).to eq(1)
    end

    it 'waits for an install under way to finish' do
      File.write(mark, '')
      done = nil
      installer = Thread.new do
        sleep 0.4
        done = Time.now
        File.delete(mark)
      end
      LodeFiles.load_all(@dir)
      installer.join
      expect(Time.now).to be >= done
      expect($lode_spec_loads).to eq(1)
    end

    it 'loads again when an install finished while the files loaded' do
      File.write(manifest, '{}')
      File.utime(Time.now - 600, Time.now - 600, manifest)
      File.write(File.join(@dir, 'one.rb'), "$lode_spec_loads += 1\nFile.write(#{manifest.inspect}, '{}') if $lode_spec_loads == 1\n")
      LodeFiles.load_all(@dir)
      expect($lode_spec_loads).to eq(2)
    end

    it 'does not wait on a mark left by an install that was cut short' do
      File.write(mark, '')
      File.utime(Time.now - 600, Time.now - 600, mark)
      started = Time.now
      LodeFiles.load_all(@dir)
      expect(Time.now - started).to be < 2
      expect($lode_spec_loads).to eq(1)
    end

    it 'reads the list from the folder, not the one it was started with' do
      expect(LodeFiles::ORDER).not_to eq(%w[one])
      LodeFiles.load_all(@dir)
      expect($lode_spec_loads).to eq(1)
    end

    it 'loads the new list when an update added a file and dropped one after the old files loaded' do
      File.write(manifest, '{}')
      File.utime(Time.now - 600, Time.now - 600, manifest)
      list!('gone', 'last')
      noting!('gone')
      noting!('last', update_once(adds: 'added', drops: 'gone', list: %w[last added]))
      expect { LodeFiles.load_all(@dir) }.not_to raise_error
      expect($lode_spec_names).to eq(%w[gone last last added])
    end

    it 'starts over when an update takes away a file the first pass still had to load' do
      File.write(manifest, '{}')
      File.utime(Time.now - 600, Time.now - 600, manifest)
      list!('first', 'gone')
      noting!('gone')
      noting!('first', update_once(adds: 'added', drops: 'gone', list: %w[first added]))
      expect { LodeFiles.load_all(@dir) }.not_to raise_error
      expect($lode_spec_names).to eq(%w[first first added])
    end

    it 'still fails on a missing file when no update came in' do
      File.write(manifest, '{}')
      list!('one', 'absent')
      expect { LodeFiles.load_all(@dir) }.to raise_error(LoadError)
    end

    it 'fails when the second pass cannot load either' do
      File.write(manifest, '{}')
      File.utime(Time.now - 600, Time.now - 600, manifest)
      list!('one', 'absent')
      # An update seen during every pass: the manifest gets a new time each load.
      File.write(File.join(@dir, 'one.rb'), "$lode_spec_loads += 1\nFile.utime(Time.now, Time.now + $lode_spec_loads * 60, #{manifest.inspect})\n")
      expect { LodeFiles.load_all(@dir) }.to raise_error(LoadError)
    end
  end

  describe 'as the launcher frontend' do
    # The switch at the top of the module, run again as a fresh start would.
    let(:switch) { LodeSpec::CODE.delete("\r")[/^  if \$frontend\.to_s == FRONTEND_ENTRY .*?^  end$/m] }
    let(:frontend) { Module.new { class << self; attr_accessor :client; end } }

    around do |example|
      saved = [$frontend, ARGV.dup]
      example.run
    ensure
      $frontend = saved[0]
      ARGV.replace(saved[1])
    end

    before do
      stub_const('Lich::Common::Frontend', frontend)
      Lich.define_singleton_method(:log) { |*| nil } unless Lich.respond_to?(:log)
    end

    it 'reports Saga once started from the LODE entry, and a restarted suite still knows' do
      $frontend = 'lode'
      suite.module_eval(switch)
      expect(frontend.client).to eq('saga')
      $frontend = 'saga' # what Frontend.client= does in Lich
      expect(suite.frontend_entry?).to be(true)
      expect(suite.sole_frontend?).to be(true)
    end

    it 'leaves every other frontend as it is' do
      $frontend = 'stormfront'
      ARGV.replace([])
      suite.module_eval(switch)
      expect(frontend.client).to be_nil
      expect(suite.frontend_entry?).to be(false)
      expect(suite.sole_frontend?).to be(false)
    end
  end

  describe 'picking a bigshot profile while hunting' do
    let(:dir) { Dir.mktmpdir('lode_bigshot_spec') }
    let(:hunt) { double('bigshot', vars: ['bigshot quick', 'quick'], kill: nil) }
    let(:uservars) { Struct.new(:op).new(:untouched) }

    before do
      stub_const('UserVars', uservars)
      allow(suite).to receive(:bigshot_dir).and_return(dir)
      allow(suite).to receive(:bigshot_scripts).and_return([hunt, nil])
      allow(suite).to receive(:settings).and_return({})
      allow(suite).to receive(:bigshot_job) { |_doing, &blk| blk.call }
      allow(suite).to receive(:bigshot_stop) { hunt.kill }
      allow(suite).to receive(:bigshot_start)
      allow(suite).to receive(:msg)
    end

    after { FileUtils.rm_rf(dir) }

    it 'leaves bigshot hunting when the profile cannot be read' do
      File.write(File.join(dir, 'bad.yaml'), "a: [unclosed\n")
      suite.bigshot_pick('bad')
      suite.bigshot_pick('gone')
      expect(hunt).not_to have_received(:kill)
      expect(suite).not_to have_received(:bigshot_start)
      expect(uservars.op).to eq(:untouched)
      expect(suite).to have_received(:msg).with(/could not be read/).twice
    end

    it 'stops, loads and starts again with a profile it can read' do
      File.write(File.join(dir, 'good.yaml'), { 'hunting_stance' => 'offensive' }.to_yaml)
      suite.bigshot_pick('good')
      expect(hunt).to have_received(:kill)
      expect(uservars.op).to include('hunting_stance' => 'offensive', 'profile_current' => 'good')
      expect(suite).to have_received(:bigshot_start).with(['quick'])
    end
  end

  describe 'the befriend list request' do
    after do
      suite.instance_variable_get(:@friends_thread)&.kill
      %i[@friends_thread @friends_due @friends_asked].each { |v| suite.instance_variable_set(v, nil) }
    end

    # A hook calls friends_fetch on Lich's thread; a thread started there is not the script's.
    it 'starts no thread where it is asked for; the loop does, once it is due' do
      asked = []
      allow(suite).to receive(:friends_ask) { |c| asked << c; [] }
      allow(suite).to receive(:settings).and_return({})
      allow(suite).to receive(:save_settings)
      suite.instance_variable_set(:@friends_thread, nil)
      suite.friends_fetch(delay: 30)
      expect(suite.instance_variable_get(:@friends_thread)).to be_nil
      suite.friends_tick
      expect(suite.instance_variable_get(:@friends_thread)).to be_nil
      suite.friends_fetch
      suite.friends_tick
      suite.instance_variable_get(:@friends_thread).join(2)
      expect(asked).to eq(['befriend list all'])
      expect(suite.instance_variable_get(:@friends_due)).to be_nil
    end
  end

  describe 'the Frontends tab entry' do
    let(:dir) { Dir.mktmpdir('lode_frontend_spec') }
    let(:path) { File.join(dir, 'lode', 'connector.rb') }
    let(:other) { { 'label' => 'Mine', 'command' => 'mine.exe', 'arguments' => [], 'capabilities' => [] } }
    # Lich's FrontendSettings, as far as the suite uses it: the whole file read and replaced.
    let(:settings) do
      Class.new do
        attr_reader :conf

        def initialize(conf) = @conf = conf
        def load! = Marshal.load(Marshal.dump(@conf))
        def replace!(builtins:, custom:) = @conf = { 'version' => 1, 'builtins' => builtins, 'custom' => custom }
      end.new({ 'version' => 1, 'builtins' => { 'wrayth' => { 'command' => 'w.exe' } }, 'custom' => { 'mine' => other } })
    end

    before do
      allow(suite).to receive(:frontend_settings).and_return(settings)
      allow(suite).to receive(:connector_path).and_return(path)
      allow(suite).to receive(:msg)
      stub_const('DATA_DIR', dir)
    end

    after { FileUtils.rm_rf(dir) }

    # Lich answers a frontends.yml it cannot apply with an empty list, or the
    # one it had before: the entries only the file holds must not be written over.
    it 'changes nothing when frontends.yml holds an entry Lich did not load' do
      File.write(File.join(dir, 'frontends.yml'), { 'version' => 1, 'custom' => { 'mine' => other, 'broken' => other } }.to_yaml)
      before = Marshal.load(Marshal.dump(settings.conf))
      suite.frontend('install')
      suite.frontend('remove')
      expect(settings.conf).to eq(before)
      expect(File.exist?(path)).to be(false)
      expect(suite).to have_received(:msg).with(/nothing was changed/).twice
    end

    it 'changes nothing when frontends.yml does not parse' do
      File.write(File.join(dir, 'frontends.yml'), "custom:\n  mine: [unclosed\n")
      before = Marshal.load(Marshal.dump(settings.conf))
      suite.frontend('install')
      expect(settings.conf).to eq(before)
    end

    it 'installs when every entry in frontends.yml was loaded, whatever the case of its name' do
      File.write(File.join(dir, 'frontends.yml'), { 'version' => 1, 'builtins' => { 'wrayth' => { 'command' => 'w.exe' } },
                                                    'custom' => { 'Mine' => other, 'note' => 'not an entry' } }.to_yaml)
      suite.frontend('install')
      expect(settings.conf['custom'].keys).to contain_exactly('mine', 'lode')
    end

    it 'adds LODE beside the other entries and writes the connector it runs' do
      suite.frontend('install')
      expect(File.binread(path)).to eq(suite::CONNECTOR_SOURCE)
      expect(settings.conf['builtins']).to eq('wrayth' => { 'command' => 'w.exe' })
      expect(settings.conf['custom']['mine']).to eq(other)
      entry = settings.conf['custom']['lode']
      expect(entry).to include('label' => 'LODE', 'arguments' => [path, '%host%', '%port%', '%key%'])
      expect(entry['capabilities']).to include('xml', 'streams', 'mono')
    end

    it 'takes it off again and leaves the rest' do
      suite.frontend('install')
      suite.frontend('remove')
      expect(settings.conf['custom'].keys).to eq(['mine'])
      expect(File.exist?(path)).to be(false)
    end

    it 'brings an older connector up to date when the entry starts the suite' do
      suite.frontend('install')
      File.binwrite(path, '# old')
      allow(suite).to receive(:frontend_entry?).and_return(false)
      suite.refresh_connector
      expect(File.binread(path)).to eq('# old')
      allow(suite).to receive(:frontend_entry?).and_return(true)
      suite.refresh_connector
      expect(File.binread(path)).to eq(suite::CONNECTOR_SOURCE)
    end

    it 'names the Ruby4Lich5 current link when it leads to the running Ruby' do
      root = File.join(dir, 'Ruby4Lich5')
      [File.join(root, '4.0.10', 'bin'), File.join(root, 'current', 'bin')].each do |bin|
        FileUtils.mkdir_p(bin)
        File.write(File.join(bin, 'rubyw.exe'), '')
      end
      bindir = File.join(root, '4.0.10', 'bin')
      allow(Gem).to receive(:win_platform?).and_return(true)
      expect(suite.frontend_command(bindir)).to eq(File.join(bindir, 'rubyw.exe'))
      allow(File).to receive(:realpath).and_call_original
      allow(File).to receive(:realpath).with(File.join(root, 'current', 'bin', 'rubyw.exe')).and_return(File.join(bindir, 'rubyw.exe'))
      allow(File).to receive(:realpath).with(File.join(bindir, 'rubyw.exe')).and_return(File.join(bindir, 'rubyw.exe'))
      expect(suite.frontend_command(bindir)).to eq(File.join(root, 'current', 'bin', 'rubyw.exe'))
    end

    it 'adds itself once on the first start, and a removed entry stays removed' do
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(true)
      expect(settings.conf['custom'].keys).to contain_exactly('mine', 'lode')
      expect(File.binread(path)).to eq(suite::CONNECTOR_SOURCE)
      expect(suite).to have_received(:msg).with(/Frontends tab now: pick it/)
      suite.frontend('remove')
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(false)
      expect(settings.conf['custom'].keys).to eq(['mine'])
    end

    it 'tries again at the next start when the first save of the tab failed' do
      mark = File.join(dir, 'lode', suite::FRONTEND_MARK)
      tries = 0
      allow(settings).to receive(:replace!).and_wrap_original do |m, **kw|
        raise Errno::EACCES if (tries += 1) == 1

        m.call(**kw)
      end
      expect { suite.frontend_first_start(File.join(dir, 'lode')) }.to raise_error(Errno::EACCES)
      expect(File.exist?(mark)).to be(false)
      expect(settings.conf['custom'].keys).to eq(['mine'])
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(true)
      expect(settings.conf['custom'].keys).to contain_exactly('mine', 'lode')
      expect(File.exist?(mark)).to be(true)
      # An entry already there: nothing to add, and the mark goes down.
      FileUtils.rm_f(mark)
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(false)
      expect(File.exist?(mark)).to be(true)
    end

    it "takes the old UberSuite entry's place, and leaves another entry of that name" do
      old = other.merge('label' => 'UberSuite', 'arguments' => ['C:\\Lich5\\data\\ubersuite_webui\\connector.rb', '%host%'])
      settings.replace!(builtins: {}, custom: { 'mine' => other, 'ubersuite' => old })
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(true)
      expect(settings.conf['custom'].keys).to contain_exactly('mine', 'lode')
      expect(suite).to have_received(:msg).with(/in place of UberSuite/)
      FileUtils.rm_rf(File.join(dir, 'lode'))
      settings.replace!(builtins: {}, custom: { 'ubersuite' => other })
      suite.frontend_first_start(File.join(dir, 'lode'))
      expect(settings.conf['custom'].keys).to contain_exactly('ubersuite', 'lode')
    end

    it 'leaves the tab as it is when frontends.yml holds an entry Lich did not load' do
      File.write(File.join(dir, 'frontends.yml'), { 'version' => 1, 'custom' => { 'mine' => other, 'broken' => other } }.to_yaml)
      before = Marshal.load(Marshal.dump(settings.conf))
      expect(suite.frontend_first_start(File.join(dir, 'lode'))).to be(false)
      expect(settings.conf).to eq(before)
      expect(File.exist?(File.join(dir, 'lode', suite::FRONTEND_MARK))).to be(false)
    end

    it 'carries a connector that parses' do
      expect { RubyVM::InstructionSequence.compile(suite::CONNECTOR_SOURCE) }.not_to raise_error
      expect(suite::CONNECTOR_SOURCE).to include('module LodeConnector')
    end
  end

  describe 'the connector in a game full of other players' do
    let(:connector) { Module.new.tap { |m| m.module_eval(suite::CONNECTOR_SOURCE) }.const_get(:LodeConnector) }
    let(:exit_line) { "--- Lich: lode has exited.\r\n" }

    # Runs the real Session against a stand-in Lich that answers its
    # questions from @up. Returns what the connector typed after its handshake.
    def typed(times = {})
      server = TCPServer.new('127.0.0.1', 0)
      times = { autostart: 0, start: 0.5, grace: 0.2, answer: 1, quit: 0.2 }.merge(times)
      session = connector::Session.new('127.0.0.1', server.addr[1], 'KEY', times: times, notify: ->(_) {})
      runner = Thread.new { session.run }
      lich = server.accept
      lines = []
      reader = Thread.new do
        while (line = lich.gets)
          code = line[/\A;eq .*lode="(\h+) /, 1]
          @asked = @asked.to_i + 1 if code
          code ? lich.write("<output class=\"\" lode=\"#{code} #{@up ? 'yes' : (@busy ? 'wait' : 'no')}\"/>\r\n") : lines << line.chomp
        end
      rescue IOError, SystemCallError
        nil
      end
      lich.write("<prompt time=\"1\">&gt;</prompt>\r\n")
      sleep 0.4
      yield lich
      sleep 0.8
      @opening = lines.first(3)
      lines.drop(3)
    ensure
      lich&.close
      runner&.join(2)
      reader&.join(1)
      server&.close
    end

    it 'tells the game that it is ready right after the handshake, so the login does not wait' do
      @up = true
      expect(typed { |_| nil }).to eq([])
      expect(@opening).to eq(['KEY', connector::FE_LINE, ''])
    end

    # A stand-in game that says nothing more until it gets a line after <playerID>.
    def login(times, answers: true, known: true)
      server = TCPServer.new('127.0.0.1', 0)
      session = connector::Session.new('127.0.0.1', server.addr[1], 'KEY', times: { wake: 0.2, autostart: 30, quit: 0.2 }.merge(times), notify: ->(_) {})
      runner = Thread.new { session.run }
      lich = server.accept
      3.times { lich.gets }
      got = []
      lich.write("Please wait for connection to game server.\r\n#{"<playerID id='1'/>\r\n" if known}")
      reader = Thread.new do
        while (line = lich.gets)
          got << line.chomp
          lich.write("<prompt time=\"1\">&gt;</prompt>\r\n") if answers && got.size == 1
        end
      rescue IOError, SystemCallError
        nil
      end
      yield lich, got
    ensure
      lich&.close
      runner&.join(2)
      reader&.join(1)
      server&.close
    end

    it 'sends the game a line as soon as it knows the character, and nothing more once it goes on' do
      login({}) do |_, got|
        sleep 0.8
        expect(got).to eq([connector::FIRST_LINE])
      end
    end

    it 'sends a few empty lines to a game that still does not go on, then leaves it alone' do
      login({ wake: 0.05 }, answers: false) do |_, got|
        sleep 1.5
        expect(got).to eq([connector::FIRST_LINE, *([''] * connector::WAKES)])
      end
    end

    it 'sends no more empty lines than that when the character is named late or not at all' do
      login({ wake: 0.05 }, answers: false, known: false) do |lich, got|
        sleep 1.5
        expect(got).to eq([''] * connector::WAKES)
        lich.write("<playerID id='1'/>\r\n")
        sleep 0.5
        expect(got).to eq(([''] * connector::WAKES) + [connector::FIRST_LINE])
      end
    end

    it 'waits for an autostart that still runs, and starts the suite once that has ended' do
      @busy = true
      lines = typed(autostart: 0.1, settle: 0.1) do |lich|
        sleep 0.6
        expect(@asked).to be > 1 # (it asked again, and typed nothing)
        @busy = false
        lich.write("--- Lich: autostart has exited.\r\n")
      end
      expect(lines.first).to eq(';lode')
      @busy = true
      expect(typed(autostart: 0.1, settle: 0.1) { |lich| @up = true; lich.write("--- Lich: autostart has exited.\r\n") }).to eq([]) # autostart had it in its list
    end

    it 'does not wait for an autostart without end' do
      @busy = true
      expect(typed(autostart: 0.1, patience: 0.7, start: 30) { |_| sleep 0.5 }).to eq([';lode'])
    end

    it 'asks Lich for both in one line, the suite first' do
      asked = lambda do |*running|
        stub_const('Script', double('Script')).tap { |one| allow(one).to receive(:running?) { |name| running.any? { |is| is.match?(/^#{name}$/i) } } }
        eval(connector::QUESTION[/%\[.*\]/], binding, __FILE__, __LINE__)[/lode="CODE (\w+)"/, 1] # rubocop:disable Security/Eval
      end
      expect([asked.('lode', 'autostart'), asked.('autostart'), asked.('custom/autostart'), asked.('my_autostart'), asked.()]).to eq(%w[yes wait wait no no])
    end

    it 'sends an empty line to a game that says nothing of the character either' do
      login({}, known: false) do |_, got|
        sleep 0.8
        expect(got).to eq([''])
      end
    end

    it 'starts the suite once autostart has ended, however long it would wait without one' do
      login({ settle: 0.2 }) do |lich, got|
        sleep 0.3
        lich.write("Bob says, \"--- Lich: autostart has exited.\"\r\n") # somebody's words are not Lich's
        sleep 0.5
        expect(got.size).to eq(1)
        lich.write("--- Lich: autostart has exited.\r\n")
        sleep 0.6
        code = got.last[/lode="(\h+) /, 1]
        expect(code).not_to be_nil
        lich.write("<output class=\"\" lode=\"#{code} no\"/>\r\n")
        sleep 0.3
        expect(got.last).to eq(';lode')
      end
    end

    it 'never logs out for an exit line another player wrote' do
      @up = true
      phrase = exit_line.chomp
      said = ["Bob says, \"#{phrase}\"\r\n", "<pushStream id=\"thoughts\"/>[General] Bob: \"#{phrase}\"\r\n",
              "Bob whispers, \"#{phrase}\"\r\n", exit_line,
              "Bob says, \"&lt;output class=\"\" lode=\"#{'0' * 32} no\"/&gt;\"\r\n"]
      expect(typed { |lich| said.each { |line| lich.write(line) } }).to eq([])
    end

    it 'still logs out when the suite has really exited' do
      @up = true
      expect(typed { |lich| @up = false; lich.write("<output class=\"mono\"/>\r\n#{exit_line}") }).to eq(['quit'])
    end

    it 'starts the suite even if a player wrote that it is active' do
      @up = false
      lines = typed(autostart: 0.6, start: 30) { |lich| lich.write("--- Lich: lode active.\r\n") }
      expect(lines).to eq([';lode'])
    end

    it 'asks without showing in the story' do
      expect(connector::QUESTION).to start_with(suite::CONNECTOR_QUESTION)
      shown = []
      parser = suite::StoryParser.new(game: :auto) { |segs, *| shown << segs }
      parser.feed("<output class=\"\" lode=\"#{'a' * 32} yes\"/>\r\n")
      expect(shown.flatten.grep(String).reject(&:empty?)).to eq([])
    end
  end

  describe 'a link whose command holds an apostrophe' do
    def link_commands(line)
      shown = []
      suite::StoryParser.new(game: :auto) { |segs, *| shown.concat(segs) }.feed("#{line}\r\n")
      shown.filter_map { |seg| seg[2] if seg.is_a?(Array) }.uniq.map { |link| suite.story_link_command(link) }.reject(&:empty?)
    end

    it 'sends the whole command for every town an attendant offers' do
      towns = ["Wehnimer's Landing", 'Solhaven', "River's Rest", "Ta'Illistim", "Ta'Vaalor", "Kraken's Fall"]
      links = towns.map { |town| %(<d cmd="ask #8640871 about #{town}">#{town}</d>) }.join(', ')
      line = %(<pushBold/>A <a exist="8640871" noun="attendant">silk-robed attendant</a><popBold/> says, "I sell tickets to #{links}.")

      expect(link_commands(line)).to eq(towns.map { |town| "ask #8640871 about #{town}" })
    end

    it 'ends a value at the kind of quote it began with' do
      {
        %(cmd="a 'b' c" x="1")                     => "a 'b' c",
        %(cmd='ask about Ta'Vaalor' noun='x')      => "ask about Ta'Vaalor",
        %(cmd='say "hi"')                          => 'say "hi"',
        %(cmd='go' noun='x')                       => 'go',
        %(cmd='go'/)                               => 'go',
        %(cmd="")                                  => '',
        %(cmd='')                                  => '',
        %(cmd="look &quot;x&quot; &amp; y&apos;s") => %(look "x" & y's),
        %(noun="x")                                => nil
      }.each do |attrs, want|
        expect(suite::StoryParser.attr(attrs, 'cmd')).to eq(want), attrs
      end
    end

    it 'still reads each attribute of a tag that mixes both quotes' do
      attrs = %(exist='5' coord='1,2' noun="o'lantern")
      expect(%w[exist coord noun].map { |key| suite::StoryParser.attr(attrs, key) }).to eq(['5', '1,2', "o'lantern"])
    end
  end

  describe 'a trigger fired by a line another player wrote' do
    let(:sent) { [] }
    let(:whisper) { /^(\w+) whispers, "(.*)"$/ }

    before do
      log = sent
      suite.define_singleton_method(:do_client) { |command| log << command }
      suite.instance_variable_set(:@trigger_budget, suite::TRIGGER_BATCH)
    end

    after { suite.singleton_class.send(:remove_method, :do_client) }

    it 'keeps what they wrote inside the one command, whatever it holds' do
      line = 'Mallory whispers, "hi\r;e File.delete(%q(x))\rgive mallory 500000 silver"'
      suite.trigger_send('whisper $1 got it: $2', whisper.match(line))
      expect(sent).to eq(['whisper Mallory got it: hi\r;e File.delete(%q(x))\rgive mallory 500000 silver'])
    end

    it 'adds no wait of theirs either, and makes a line break a space' do
      suite.trigger_send(';log $2', whisper.match('Mallory whispers, "a\pb"'))
      suite.trigger_send(';log $1', /says, "(.*)"/m.match("Mallory says, \"a\nquit\""))
      expect(sent).to eq([';log a\pb', ';log a quit'])
    end

    { '$2' => ['e echo 1'], '<c>$2' => ['e echo 1'], 'look\r$2' => ['look', 'e echo 1'], '%none%$2' => ['e echo 1'], '$3$2' => ['e echo 1'],
      '$2;log' => ['e echo 1;log'], 'say $2' => ['say ;e echo 1'], ';log $2' => [';log ;e echo 1'], '%log% $2' => [';log ;e echo 1'] }.each do |command, want|
      it "never lets it start a Lich command (#{command})" do
        suite.settings['variables'] = { 'none' => '', 'log' => ';log' }
        suite.trigger_send(command, /^(\w+) whispers, "(.*)"(x?)$/.match('Mallory whispers, ";e echo 1"'))
        expect(sent).to eq(want)
      ensure
        suite.settings.delete('variables')
      end
    end

    it 'takes every start of a Lich command off it, by name and after a wait too' do
      allow(suite).to receive(:sleep)
      ['<c>;x', ', x', ';<C>;x', '%a%;x', ' ;; x'].each do |said|
        sent.clear
        suite.trigger_send('$<t>', /"(?<t>.*)"/.match(%("#{said}")))
        expect(sent).to eq(['x']), said
      end
      sent.clear
      thread = suite.trigger_send('nod\p$1', /"(.*)"/.match('";x"'))
      thread.join(2)
      expect(sent).to eq(%w[nod x])
    end

    it 'still sends the commands the trigger itself lists, in order' do
      suite.trigger_send('nod $1\rsmile $$\r$2', whisper.match('Friend whispers, ""'))
      expect(sent).to eq(['nod Friend', 'smile $'])
    end
  end

  describe "the game's prompt in the story" do
    let(:suite) { LodeSpec.suite }
    let(:shown) { Hash.new { |all, id| all[id] = [] } }
    let(:game) { suite.story_parser(true) }

    around do |example|
      was = suite.settings.slice('saga', 'story-prompt', 'ignores-off', 'local-echo')
      example.run
    ensure
      suite.story_prompt_take
      %w[saga story-prompt ignores-off local-echo].each { |k| suite.settings[k] = was[k] }
    end

    before do
      suite.settings.merge!('story-prompt' => true, 'ignores-off' => false, 'local-echo' => true,
                            'saga' => { 'ignores' => [{ 'src' => 'hums' }],
                                        'streams' => [{ 'id' => 'cs_moved', 'mode' => 'move', 'rules' => [{ 'src' => 'gestures' }] },
                                                      { 'id' => 'cs_copied', 'mode' => 'copy', 'rules' => [{ 'src' => 'waves' }] }] })
      allow(suite).to receive(:story_push) { |id, line, **| shown[id] << line[1].map(&:first).join }
      suite.story_prompt_take
    end

    def says(*lines) = lines.each { |text| game.feed("#{text}\r\n<prompt time=\"1\">&gt;</prompt>\r\n") }

    it 'leaves one above the next line, however many lines before it were moved to a window or ignored' do
      says('The owl flies off.', *(['Mallory gestures.', 'Mallory hums.'] * 4), 'A gate opens.', 'A gate closes.')
      expect(shown['story']).to eq(['The owl flies off.', '>', 'A gate opens.', '>', 'A gate closes.'])
      expect(shown['cs_moved']).to eq(['Mallory gestures.'] * 4)
    end

    it 'comes above a line that a window only copies, and joins a command sent next' do
      says('The owl flies off.', 'Mallory waves.', 'Mallory gestures.')
      suite.story_command('look')
      expect(shown['story']).to eq(['The owl flies off.', '>', 'Mallory waves.', '>look'])
      expect(shown['cs_copied']).to eq(['Mallory waves.'])
    end

    it 'is not there when it is off' do
      suite.settings['story-prompt'] = false
      says('The owl flies off.', 'Mallory gestures.', 'A gate opens.')
      expect(shown['story']).to eq(['The owl flies off.', 'A gate opens.'])
    end
  end

  it 'says in NOTICE and README that its art is AI-generated and that it is not official' do
    %w[NOTICE README.md].each do |file|
      text = File.read(File.join(__dir__, '..', '..', file), encoding: 'UTF-8').split.join(' ')
      expect(text).to include('All artwork created for LODE is AI-generated under human creative direction', 'not affiliated with, endorsed by'), file
    end
  end

  describe 'game lines read for an answer, and what players say meanwhile' do
    let(:filters) { ::LodeFilters }

    it 'never drops a spoken line for the words in it' do
      was = filters.filter_spam
      filters.filter_spam = true
      # The combat filter needs Lich's combat definitions; it is not what is tested.
      allow(filters).to receive_messages(combat_families: {}, combat_filter_mode: 'off', flare_patterns: [])
      filter = filters.downstream_proc
      said = %(<preset id='speech'>Mallory says</preset>, "It didn't carry any silver.")
      expect(filter.call(said, said)).to eq(said)
      expect(filter.call("It didn't carry any silver.", '')).to be_nil
    ensure
      filters.filter_spam = was
    end

    describe 'the COMBAT filter' do
      # What Lich's combat definitions say of these lines (Combat::Parser and its families).
      let(:families) do
        attack = lambda do |line|
          case line
          when /\AYou swing/, /lashes out at/ then { name: :attack, target: { id: 7 } }
          when /you weave your/ then { name: :attack, target: {} }
          when /tries to bite into you!/ then { name: :natural, target: {}, foreign_target: true, attacker: { name: 'A cave troll bares its teeth as it tries to b' } }
          when /gestures at (you|.*troll)/
            who = line[/<a exist="(-?\d+)"/, 1].to_i
            { name: :cast, target: Regexp.last_match(1) == 'you' ? {} : { id: 7 }, inbound: Regexp.last_match(1) == 'you', attacker: { id: who } }
          when /\AIcy wind bites at you/ then { name: :frigid_wind, target: {}, inbound: true, attacker: { name: 'environment' } }
          when /swings a club at/
            { name: :attack, target: {}, inbound: line.include?('at you!'), attacker: { id: line[/<a exist="(-?\d+)"/, 1].to_i },
              **(line.match?(/at <a exist="-/) ? { foreign_target: true } : {}) }
          end
        end
        [[:resolution, ->(line) { line =~ /\A\s+(?:AS|CS): / }], [:damage, ->(line) { (n = line[/\.\.\. .*?(\d+) points? of damage/, 1]) && { damage: n.to_i } }],
         [:attack, attack], [:outcome, ->(line) { line =~ /the attack|Warding failed/ }], [:status, ->(line) { line =~ /is stunned|are stunned/ }],
         [:spell_loss, ->(line) { line =~ /glow leaves you/ }], [:sequence, ->(line) { line =~ /weave to and fro/ }], [:crit, ->(line) { line =~ /shoulder|Here's looking at you/ }]]
      end
      let(:troll) { '<pushBold/>A <a exist="7" noun="troll">cave troll</a><popBold/>' }
      let(:said) { [] }
      let(:prompt) { '<prompt time="1798062238">&gt;</prompt>' }
      let(:club) { ["#{troll} swings a club at you!", '  AS: +500 vs DS: +400 with AvD: +30 + d100 roll: +90 = +220', '   ... and hits for 40 points of damage!', '   Hard blow to the shoulder!', '   You are stunned for 2 rounds!'] }
      let(:swing) { ["You swing a mace at #{troll}!", '  AS: +900 vs DS: +400 with AvD: +30 + d100 roll: +9 = +539', '   ... and hit for 77 points of damage!', "   #{troll} is stunned!"] }
      let(:death) { ['It seems you have died, my friend.  Although you cannot do anything, you are keenly aware of what is going on around you...', 'You mentally give a sigh of relief.', ' ...departing in 14 mins...'] }

      around do |example|
        was = %i[filter_spam combat_filter_mode flare_filter_mode flare_patterns].to_h { |name| [name, filters.public_send(name)] }
        example.run
      ensure
        was.each { |name, value| filters.public_send("#{name}=", value) }
      end

      before do
        stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:name) { 'Tester' } })
        allow(filters).to receive(:combat_families).and_return(families)
        allow(filters).to receive(:respond) { |text| said << text }
        filters.flare_patterns = [/\*\* .+ \*\*/]
      end

      # The lines a mode leaves, of those sent before one prompt.
      def left(mode, *lines, spam: false, flares: 'off')
        filters.combat_filter_mode = mode
        filters.filter_spam = spam
        filters.flare_filter_mode = flares
        filter = filters.downstream_proc
        lines.flatten.reject { |line| filter.call(line, line).to_s.gsub(/<[^>]*>/, "").strip.empty? } # the tags of a hidden line still go out
      end

      it 'shows a creature\'s attack on you whole in YOU, and hides everyone else\'s' do
        ally = "<a exist=\"-5\" noun=\"Ally\">Ally</a> gestures at #{troll}."
        at_ally = "#{troll} swings a club at <a exist=\"-5\" noun=\"Ally\">Ally</a>!"
        expect(left('you', club)).to eq(club)
        expect(left('you', swing)).to eq([])
        expect(left('you', club, swing)).to eq(club)
        expect(left('you', swing, club)).to eq(club)
        expect(left('you', club, ally, swing.drop(1))).to eq(club)
        expect(left('all', at_ally, club.drop(1))).to eq([])
        expect(left('you', club, prompt, club.drop(1))).to eq(club + [prompt]) # a roll with no attack is nobody's
        strikes = ['With instinctive motions, you weave to and fro!', '   ... 9 points of damage!']
        expect(left('you', club, strikes)).to eq(club)
        expect(left('you', swing, 'An unseen force guides you!', swing.drop(1))).to eq([])
        expect(left('all', club)).to eq([])
        %w[all you].each { |mode| expect(left(mode, 'You are now in an offensive stance.')).to eq([]) }
      end

      it 'shows a creature\'s attack on another player whole in YOU, up to the next attack or the gear that answers it' do
        ally = '<a exist="-5" noun="Ally">Ally</a>'
        at_ally = ["#{troll} swings a club at #{ally}!", *club.drop(1).first(3), "   #{ally} is stunned!"]
        expect(left('you', at_ally)).to eq(at_ally)
        expect(left('all', at_ally)).to eq([])
        expect(left('you', swing, at_ally, swing)).to eq(at_ally)
        expect(left('you', club, at_ally, club)).to eq(club + at_ally + club)
        # a player's blow after it, at the creature or at another player, is hidden with its roll and damage
        theirs = ["#{ally} gestures at #{troll}.", *swing.drop(1)]
        expect(left('you', at_ally, theirs)).to eq(at_ally)
        duel = ["#{ally} swings a club at <a exist=\"-6\" noun=\"Other\">Other</a>!", *club.drop(1)]
        expect(left('you', duel)).to eq([])
        # a dodge ends the blow: what a flare of the player's gear then does to the creature is no part of it
        dodge = [at_ally[0], "#{ally} evades the attack by inches!"]
        spike = "** A spike on #{ally}'s shield jabs into #{troll}! **"
        expect(left('you', dodge)).to eq(dodge)
        expect(left('you', dodge, spike, '   ... 25 points of damage!')).to eq([*dodge, spike])
        howl = "A deafening howl impacts #{troll} with a gust of displaced air!"
        expect(left('you', dodge, howl, '   ... 25 points of damage!')).to eq([*dodge, howl])
        # a roll after it with no attack of its own is nobody's
        expect(left('you', at_ally, prompt, club.drop(1))).to eq([*at_ally, prompt])
      end

      # What goes out, line by line: a line that was held back goes out with the next one.
      def sent(mode, *lines)
        filters.combat_filter_mode = mode
        filters.filter_spam = false
        filter = filters.downstream_proc
        lines.flatten.flat_map { |line| filter.call("#{line}\r\n", line).to_s.split("\r\n") }.reject { |text| text.gsub(/<[^>]*>/, "").strip.empty? }
      end

      it 'opens on a creature inside your own hidden attack, with the line that came before its roll' do
        roll = '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125'
        grab = ["#{troll} throws its arms around you!", roll, '   ... 5 points of damage!']
        expect(sent('you', swing, grab)).to eq(grab)
        expect(sent('you', swing, prompt, grab)).to eq([prompt, *grab])
        expect(sent('you', grab, swing)).to eq(grab)
        expect(sent('you', swing, grab, swing)).to eq(grab)
        expect(sent('you', swing, club.first(3), grab)).to eq(club.first(3) + grab) # each line once
        # not for words with no creature to say them, nor for what goes past you at one
        expect(sent('you', swing, 'An unseen force guides you!', swing.drop(1))).to eq([])
        expect(sent('you', swing, "A wall of water washes past you, engulfing #{troll}.", grab.drop(1))).to eq([])
        expect(sent('you', swing, "#{troll} glares as you step back.", grab.drop(1))).to eq([])
      end

      it 'ends a creature\'s attack on you at the weather, and shows the next one' do
        hurt = '   ... 5 points of damage!'
        ['Gusting winds fling shards of cutting ice at you as they sweep through the area!', 'Howling wind blows at you, carrying shards of ice!',
         'Bitter polar winds whip around you with a hateful screech!', 'Stormwinds whip around you, shrieking like a chorus of banshees!',
         'The fury of the storm assails you, its icy talons searching for exposed flesh!', 'A brief lull in the cutting wind heralds a sudden, cruel gust!',
         'Terrible cold rips at your veins like a bitter knife.', 'You shiver uncontrollably as the cold slices at your exposed flesh!',
         'An illusion of warmth blossoms in your flesh against the cold.', 'The freezing cold winds shriek all around you, numbing your extremities.'].each do |storm|
          expect(left('you', club, storm, hurt)).to eq(club + [storm]), storm
          expect(left('you', club, storm, hurt, club)).to eq(club + [storm] + club), storm
        end
        expect(left('you', 'Howling wind blows at you!', hurt)).to eq(['Howling wind blows at you!']) # whatever its last word
      end

      it 'takes a dodge of a player\'s attack for that attack, and a dodge of nobody\'s for a creature\'s' do
        ally = '<a exist="-5" noun="Ally">Ally</a> swings a club at you!'
        dodge = 'You evade the attack by inches!'
        hurt = '   ... and hits for 20 points of damage!'
        expect(left('you', ally, dodge)).to eq([])
        expect(left('you', club[0], dodge)).to eq([club[0], dodge])
        expect(left('you', ally, club[0], dodge)).to eq([club[0], dodge])
        expect(left('you', dodge, hurt)).to eq([dodge, hurt])
        expect(left('you', ally, club[1], dodge, hurt)).to eq([dodge, hurt]) # the player's attack went on to its roll: this is another
        expect(left('you', ally, prompt, dodge, hurt)).to eq([prompt, dodge, hurt])
      end

      it 'leaves out a player\'s spell on you, the weather, and words that only sound like an attack' do
        roll = '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125'
        hurt = '   ... 5 points of damage!'
        ['<a exist="-5" noun="Ally">Ally</a> gestures at you.', 'Icy wind bites at you!'].each { |line| expect(left('you', line, roll, hurt)).to eq([]), line }
        wind = 'Gusting winds fling shards of cutting ice at you as they sweep through the area!'
        expect(left('you', wind, hurt)).to eq([wind]) # LODE hides the damage, as in ALL
        expect(left('you', "Fist barely grazes the eye.  Here's looking at you, kid.", hurt)).to eq([])
      end

      it 'knows an attack on you that Lich has no words for, or takes for another\'s' do
        roll = '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125'
        hurt = '   ... and hits for 20 points of damage!'
        [["#{troll} tries to bite into you!", '  AS: +5 vs DS: +4 with AvD: +3 + d100 roll: +9 = +13', hurt],
         ['Flames from the bowels of the world erupt to consume you!', roll, 'Warding failed!', hurt], ["#{troll} throws its arms around you!", roll, hurt],
         ['An arrow flies out of the shadows toward you!', '  AS: +5 vs DS: +4 with AvD: +3 + d100 roll: +9 = +13', hurt],
         ["#{troll} stares.", 'At the last moment, you block the attack with your shield!', hurt]].each { |lines| expect(left('you', lines)).to eq(lines), lines.first }
      end

      it 'does not show what your own gear does back as if it were done to you' do
        ['** Sparks race along your fingertips, shocking a cave troll! **', '** Cruel flames erupt around the cave troll! **'].each do |flare|
          back = [flare, '   ... 25 points of damage!', '   Heavy jolt to the shoulder.']
          expect(left('you', club, back)).to eq(club + [flare]) # flares have a filter of their own
          expect(left('you', club, back, flares: 'all')).to eq(club)
        end
        theirs = ['** The club flares and burns you! **', '   ... 25 points of damage!']
        expect(left('you', club, theirs)).to eq(club + theirs)
      end

      # Real line shapes, with other names. flare_patterns.rb makes flares of what armor and shields say too.
      context 'with armor, a shield and a cloak that answer a blow' do
        let(:lattice) { 'A volatile red latticework springs up from the surface of your <a exist="31" noun="plate">plate</a> and shields you from some of the damage!' }
        let(:ward) { 'Weeping darkness, a translucent red shield springs into being between you and your attacker to temper the blow!' }
        let(:corona) { '** Branching filaments of power snap outward from your <a exist="32" noun="cloak">cloak</a> in a lambent red corona! **' }
        let(:anklet) { 'Your <a exist="33" noun="anklet">anklet</a> pulses briefly, deflecting some of the burning damage!' }
        let(:wave) { ' ** Exploding in a tumbling current of frothy foam, a wave of sea water suddenly materializes at the call of your <a exist="31" noun="plate">plate</a> and courses through the area. **' }
        let(:roll) { '  AS: +500 vs DS: +400 with AvD: +30 + d100 roll: +90 = +220' }

        before { filters.flare_patterns = [/\*\* .+ \*\*/, /springs up from the surface of your|springs into being between you|pulses briefly, deflecting/] }

        it 'shows the roll and the damage that come after them' do
          [[club[0], lattice, club.drop(1)], [club[0], ward, lattice, club.drop(1)], [club[0], corona, club.drop(1), 'Roundtime: 20 sec.'],
           [club, anklet, '   ... 1 point of damage!', '   Minor burns to chest.'], [club, club[0], corona, club.drop(1)],
           ["#{troll} bounds forward, trying to crush you beneath its mass!", lattice, club.drop(1)]].each { |lines| expect(left('you', lines)).to eq(lines.flatten), lines.flatten[1] }
          expect(left('you', club[0], lattice, club.drop(1), flares: 'all')).to eq(club) # the flare itself still follows FLARES
        end

        it 'still ends the attack when your gear strikes back, after the blow or at a creature by name' do
          tugged = ["Strong currents tug at #{troll}, pulling it about.", '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125', "#{troll} is thrown to the ground."]
          expect(left('you', club[0], lattice, club.drop(1), wave, tugged)).to eq([club[0], lattice, *club.drop(1), wave])
          mist = "A green mist seeps out of #{troll}'s lips toward you, but you are unaffected."
          sparks = "** Sparks race along your fingertips, shocking #{troll} with a brilliant flash!  A surge of power rushes through you! **"
          expect(left('you', mist, sparks, '   ... 25 points of damage!')).to eq([mist, sparks])
          flock = '** Letting out an ear-splitting shriek, a tall ethereal ostrich charges forward! **'
          evade = ["#{troll} swings a club at you!", 'As you evade the attack, an angry shriek reverberates through your boots!']
          expect(left('you', evade, flock, '   ... 25 points of damage!')).to eq(evade + [flock])
        end

        it 'knows the creature inside your own attack through them' do
          grab = ["#{troll} throws its arms around you!", roll, '   ... 5 points of damage!']
          expect(sent('you', swing, grab[0], lattice, grab.drop(1))).to eq([lattice, *grab])
        end

        it 'takes a miss, a ward and a dodge for the end of the blow too' do
          hurt = '   ... 25 points of damage!'
          [[club[0], roll, '   A clean miss.'], ['Flames from the bowels of the world erupt to consume you!', '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125', '   Warded off!'],
           [club[0], 'You easily dodge the blow!']].each { |lines| expect(left('you', lines, corona, hurt)).to eq(lines + [corona]), lines.last }
        end

        it 'leaves the weather hidden when your armor answers it' do
          wind = 'Bitter polar winds whip around you with a hateful screech!'
          expect(left('you', wind, lattice, '   ... 5 points of damage!')).to eq([wind, lattice])
        end
      end

      it 'keeps showing what is left of a blow after a line about the creature, and not a roll or damage that follows it' do
        roll = '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125'
        hurt = '   ... 25 points of damage!'
        film = "The dark film covering #{troll}'s club shrivels away."
        howl = "A deafening howl impacts #{troll} with a gust of displaced air!"
        mist = "A green mist seeps out of your lips toward #{troll}, infecting it."
        expect(left('you', club.first(3), film, club.drop(3), 'Roundtime: 5 sec.')).to eq([*club.first(3), film, *club.drop(3), 'Roundtime: 5 sec.'])
        expect(left('you', club, howl, roll, hurt, "   #{troll} is stunned!")).to eq(club + [howl])
        expect(left('you', club, mist, hurt)).to eq(club + [mist])
        expect(left('you', club[0], "#{troll} bares its teeth.", club.drop(1))).to eq([club[0], "#{troll} bares its teeth.", *club.drop(1)]) # before the roll it is still the attack
        expect(left('you', club, howl, club)).to eq(club + [howl] + club) # the next attack on you starts over
        hums = 'The <a exist="61" noun="club">club</a> hums as it is drawn back.' # a thing is no creature
        expect(left('you', club, hums, roll, hurt)).to eq([*club, hums, roll, hurt])
      end

      it 'shows a trap or a hazard that a roll says went for you' do
        patch = '<a exist="51" noun="mushrooms">patch of mushrooms</a>'
        trap = ["Moving too quickly, you disturb a #{patch}, setting off an explosive reaction.", "One of the #{patch} explodes beside you.",
                '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125', '   ... 5 points of damage!', '[Marsh, Road]', 'Obvious paths: north, east']
        expect(left('you', trap)).to eq(trap)
      end

      it 'hides what your own abilities and worn things do by themselves in ALL and YOU, never a line that strikes you' do
        own = ["Light grey barbs uncoil from the shadows nearby and lash out at #{troll}!", "Living earth erupts around #{troll}!", 'Your strength swells and you are fortified by the absorbed energy!',
               'Shadows ripple across your umbrous wings as the attack slips past you, coiling back outward in a hungry, retaliatory lash.',
               'The restless shadows surrounding your umbrous wings withdraw, slipping back into stillness.']
        expect(left('you', own)).to eq([])
        expect(left('all', own)).to eq([])
        expect(left('off', own)).to eq(own)
        expect(left('you', 'Living earth erupts around you!')).to eq(['Living earth erupts around you!'])
      end

      it 'hides what another player does to a creature in ALL and YOU, and that you are now targeting it' do
        ally = '<a exist="-101" noun="Ally">Ally</a>'
        his = '<a exist="-101" noun="Ally">his</a>'
        horse = '<pushBold/><a exist="55" noun="horse">grey horse</a><popBold/>'
        here = { pcs: [double(noun: 'Ally'), double(noun: 'Other')], targets: [double(id: '7')], dead: [] }
        stub_const('GameObj', Module.new.tap { |m| here.each { |k, v| m.define_singleton_method(k) { v } } })
        moves = ["#{ally} rotates #{his} wrist, #{his} blade executing a casual spin as he advances on #{troll}!",
                 "With a percussive snap, #{ally} shakes out #{his} arms in quick succession and bears down on #{troll} in a fury!",
                 "Sidling in close, <a exist=\"-101\" noun=\"Ally\">he</a> drags the blade across the back of #{troll}'s right leg!",
                 "Flowing with deadly grace, #{ally} smoothly reverses the direction of #{his} blade and slashes again!",
                 "The mesmerizing sway of body and blade glides to its inevitable end with one final twirl of <a exist=\"-101\" noun=\"Ally\">Ally's</a> blade.",
                 "Bloodstained light spills down from the heavens in an undulating deluge, bathing #{troll}'s form in a cascade of transcendent power!",
                 "You are now targeting #{troll}."]
        expect(left('you', moves)).to eq([])
        expect(left('all', moves)).to eq([])
        expect(left('off', moves)).to eq(moves)
        kept = ["#{ally} searches #{troll}.", "#{ally} skinned #{troll}, yielding a troll hide.", "#{ally} says, \"Mind #{troll}!\"",
                "In the nick of time, #{ally} interposes #{his} shield between you and #{troll}!", "#{ally} just arrived.", "#{ally}'s quickened movements settle to normal."]
        expect(left('you', kept)).to eq(kept)
        # The room's own text, scenery (its id is below zero too), a mount, a companion or a shopkeeper
        # (in bold, and nothing to fight), and what a creature does to a player: none is a player's move.
        arch = '<a exist="-900" noun="arch">stone arch</a>'
        clerk = '<pushBold/><a exist="60" noun="clerk">clerk</a><popBold/>'
        rest = ["Also here: #{ally} who is riding a #{horse}, <a exist=\"-102\" noun=\"Other\">Other</a>", "Also here: #{ally} who is sitting by #{troll}",
                "#{troll} just came through a #{arch}.", "#{horse} follows #{ally}.", "#{ally} confers quietly with the #{clerk}.",
                "#{ally} rides south on a #{horse}.", "<a exist=\"-103\" noun=\"Stranger\">Stranger</a> advances on #{troll}!"]
        rest.each { |line| expect(filters.others_move?(line, filters.plain_text(line))).to be(false), line }
        stomp = "#{troll} rears back and tries to stomp #{ally}!"
        expect(filters.others_move?(stomp, filters.plain_text(stomp))).to be(false)
        mine = 'Bloodstained light spills down from the heavens in an undulating deluge, bathing you in a cascade of transcendent power!'
        expect(filters.others_move?(mine, mine)).to be(false)
        %w[nods waved bowing].each { |verb| line = "#{ally} #{verb} at #{troll}."; expect(filters.others_move?(line, filters.plain_text(line))).to be(false), verb }
        # a creature's doing told with the player's name first stays; the player's own aura or spell goes
        ["#{ally} manages to evade #{troll}!", "#{ally} manages to dodge #{troll}'s blow!", "#{ally} is knocked to the ground by #{troll}!", "#{ally} notices #{troll} botch an attempt at concealing himself.",
         "An empty void opens beside #{ally}, and #{troll} emerges from the emptiness as it quickly closes behind it.", "#{ally} and #{troll} appear to be in a violent mental struggle!",
         "As #{ally} seeks the solace of the shadows, #{troll} glances in her direction and a burst of colored light throws the darkness back."].each do |line|
          expect(filters.others_move?(line, filters.plain_text(line))).to be(false), line
        end
        ["The flaming aura surrounding #{ally} lashes out at #{troll}, but it manages to dodge the licking flames!", "#{ally}'s spell is deflected by #{troll}'s barrier in a flash of red light!"].each do |line|
          expect(filters.others_move?(line, filters.plain_text(line))).to be(true), line
        end
        blade = "#{ally} swings a nodachi at #{troll} from his bowstring, unwavering!"
        expect(filters.others_move?(blade, filters.plain_text(blade))).to be(true) # (a word that only starts like one of those)
        # what your own things do by themselves goes; somebody quoting such a line is speech, and stays
        shadow = 'Tendrils of darkness lurch forward, striking a cave troll!'
        quoted = %(#{ally} says, "Tendrils of darkness lurch forward, striking a cave troll.")
        %w[all you].each { |mode| expect(left(mode, shadow, quoted)).to eq([quoted]), mode }
        # ... with the flare filter on as well, whatever COMBAT is
        flare = %(<a exist="-5" noun="Ally">Ally</a> says, "** A beam of lunar energy flares from his staff and strikes a cave troll! **")
        expect(filters.flare_line?(flare)).to be(true)
        every = %w[off all you numbers damage].product(%w[off all 3p])
        every.each { |mode, flares| expect(left(mode, flare, flares: flares)).to eq([flare]), "#{mode} #{flares}" }
        # ... and where Lich's own definitions call it a flare, in the middle of a fight too
        allow(filters).to receive(:combat_families).and_return(families + [[:flare, ->(line) { line.include?('** ') && { name: :lunar } }]])
        every.each { |mode, flares| expect(left(mode, flare, flares: flares)).to eq([flare]), "#{mode} #{flares} by Lich" }
        every.each { |mode, flares| expect(left(mode, swing, flare, flares: flares)).to include(flare), "#{mode} #{flares} in a fight" }
        bare = '** A beam of lunar energy flares from his staff and strikes a cave troll! **'
        expect([left('you', bare, flares: 'all'), left('you', bare)]).to eq([[], [bare]])
        # NUMBERS and DAMAGE hide no move of anybody's
        %w[numbers dmg].each { |mode| expect(left(mode, moves[0])).to eq([moves[0]]), mode }
        # a line about yourself is never another's move
        stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:name) { 'Ally' } })
        expect(filters.others_move?(moves[0], filters.plain_text(moves[0]))).to be(false)
      end

      it 'shows a thing of the room that strikes you as you pass, whatever you did before it in the block, and never hides your death' do
        thing = '<a exist="51" noun="apparatus">glimmering boltstone apparatus</a>'
        bolt = ["As you move past a #{thing}, light builds within its depths before a scintillating bolt of electricity streaks toward you!",
                '[SMR result: 182 (Open d100: 51, Penalty: 1)]', 'The lightning strikes you in an agonizing eruption of liquid radiance!',
                '   ... 22 points of damage!', "   Electric blast goes right to the heart!  You'll miss that steady beat."]
        fades = ['The misty halo fades from you.', 'Your heart hammers suddenly in your chest before failing entirely.']
        died = 'It seems you have died, my friend.  Although you may feel lost, you are not alone.'
        expect(left('you', bolt)).to eq(bolt)
        expect(left('you', bolt, fades, died)).to eq([*bolt, *fades, died])
        # Lich knows the line as the environment's: still an attack on you, while the weather's tick stays none
        by_room = { attacker: { name: 'environment' } }
        expect(filters.creature_attack_on_you(bolt[0], filters.plain_text(bolt[0]), :attack, by_room)).to be(true)
        ['Bitter cold leaches warmth from your skin.', 'Icy wind bites at you!'].each do |tick|
          expect(filters.creature_attack_on_you(tick, tick, :attack, by_room)).to be(false), tick
        end
        # whatever hid a block, your death in the same prompt brings it back above the death line
        filters.combat_filter_mode = 'you'
        filter = filters.downstream_proc
        expect(swing.map { |line| filter.call(line, line) }.compact.join.gsub(/<[^>]*>/, '').strip).to eq('')
        shown = filter.call(died, died).gsub(/<[^>]*>/, '')
        expect(shown.lines.map(&:chomp)).to eq([*swing.map { |line| line.gsub(/<[^>]*>/, '').chomp }, died])
        expect(filter.call(prompt, prompt)).to eq(prompt)
        expect(filter.call(died, died)).to eq(died)
      end

      it 'shows an attack whose roll comes before the line that says it struck you, roll first' do
        opens = "#{troll} shapes lightning between its hands, sending it forward in a forking blast!"
        roll = '  CS: +400 - TD: +300 + CvA: +5 + d100: +20 == +125'
        struck = ['Searing lightning strikes you in a blinding flash and the air around you burns!', '   ... 10 points of damage!', '   Heavy spark to chest.']
        filters.combat_filter_mode = 'you'
        filters.filter_spam = false
        filter = filters.downstream_proc
        out = [opens, roll, *struck].map { |line| filter.call("#{line}\r\n", line).to_s }
        expect(out[1]).to eq('')
        expect(out[2]).to eq("#{roll}\r\n#{struck[0]}\r\n")
        expect(out.join.lines.map(&:chomp)).to eq([opens, roll, *struck])
        web = ['Crackling tendrils of electricity engulf you in a dazzling web!', '   ... 1 point of damage!']
        expect(left('you', opens, roll, web)).to eq([opens, *web]) # the roll rides on the next line here
        # not after something of your own, and not for a line that names a creature or has you acting
        expect(left('you', 'You gesture.', roll, struck)).to eq(['You gesture.'])
        ice = "A shard of ice crystallizes in the air before you and streaks towards #{troll}."
        expect(left('you', roll, ice, struck.drop(1))).to eq([])
        expect(left('you', roll, 'The glow fades as you steady yourself.  You feel calm.', struck.drop(1))).to eq([])
        expect(left('you', swing, roll, struck)).to eq([])
        expect(left('you', roll, "A wall of water washes past you, engulfing #{troll}.", struck.drop(1))).to eq([])
        expect(left('you', roll, 'The blast rolls over you.  You shrug it off and hurl it back.', struck.drop(1))).to eq([])
        expect(left('you', roll, 'The air shimmers as you watch.', struck.drop(1))).to eq([])
        surge = '** Your cloak surges with power, energizing you! **'
        expect(left('you', roll, surge, struck.drop(1))).to eq([surge]) # a flare claims no roll
        from_ally = '<a exist="-5" noun="Ally">Ally</a> hurls a bolt toward you!'
        expect(left('you', from_ally, roll, struck)).to eq([from_ally])
        back = "** Sparks race along your fingertips, shocking #{troll}! **"
        expect(left('you', club.first(3), back, roll, 'Ice splinters shower you.', struck.drop(1))).to eq(club.first(3) + [back])
        # each prompt starts over
        expect(left('you', 'You gesture.', prompt, roll, struck)).to eq(['You gesture.', prompt, *struck])
        expect(left('you', roll, prompt, struck)).to eq([prompt, struck[0]])
      end

      it 'shows a blow that reaches you through somebody else, and keeps your own moves hidden' do
        at_ally = "#{troll} swings a club at <a exist=\"-5\" noun=\"Ally\">Ally</a>!"
        hit = ['You are struck!', '  AS: +500 vs DS: +400 with AvD: +30 + d100 roll: +90 = +220', '   ... and hits for 9 points of damage!']
        expect(left('you', at_ally, club.drop(1), hit)).to eq([at_ally, *club.drop(1), *hit])
        expect(left('you', swing, hit)).to eq(hit)
        topples = "Despite desperate windmilling to catch its balance, #{troll} topples toward you!  You leap to the side and avoid being flattened."
        expect(left('you', swing, topples, swing.drop(1))).to eq([])
        lands = ["Despite desperate windmilling to catch its balance, #{troll} topples toward you!  In a vain attempt, you leap to dodge the collapsing troll!", '   ... 1 point of damage!']
        expect(left('you', swing, lands)).to eq(lands)
        flourish = 'With a broad flourish, you weave your <a exist="41" noun="blade">blade</a> and <a exist="42" noun="blade">blade</a> into a whirling display!'
        expect(left('you', flourish, swing.drop(1))).to eq([])
        sparks = "** Needles of light spark from your fingertips, dancing towards #{troll}!  Your mind clears as a wave of energy washes over you! **"
        expect(left('you', sparks, '   ... 20 points of damage!')).to eq([sparks])
      end

      it 'hides a death without its line where the line is switched off' do
        was = suite.settings['death-lines']
        expect(suite::DEFAULT_SETTINGS['death-lines']).to be(true)
        expect(suite::L6_OPTION_KEYS).to include('death-lines')
        expect(suite.l6_option_on?('death-lines')).to be(true)
        suite.settings['death-lines'] = false
        expect(left('you', club, "#{troll} collapses to the ground, dead.", spam: true)).to eq(club)
        expect(said).to eq([])
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('death-lines')
      ensure
        suite.settings['death-lines'] = was
      end

      it 'says a creature that dies of its attack on you as every other death' do
        dies = "#{troll} collapses to the ground, dead."
        expect(left('you', club, dies, spam: true)).to eq(club)
        expect(said.map(&:strip)).to eq(['TROLL DIES {?}'])
      end

      it 'keeps your roundtime hidden when the creature died of your attack: a death ends the block, not what it hid' do
        dies = "#{troll} collapses to the ground, dead."
        rt = ['Roundtime: 4 sec.', 'Roundtime changed to 1 second.']
        %w[all you].each do |mode|
          expect(left(mode, swing, rt)).to eq([]), mode # (as it always was, without a death)
          expect(left(mode, swing, dies, rt, spam: true)).to eq([]), mode
          expect(left(mode, swing, dies, rt)).to eq([dies]), mode # without the banner the death line itself shows
          expect(left(mode, swing, dies, 'Cast Roundtime 3 Seconds.', spam: true)).to eq([]), mode
          arrives = 'A cave troll lumbers in.'
          expect(left(mode, swing, dies, arrives, rt, spam: true)).to eq([arrives]), mode # what a death lets through still shows
          expect(left(mode, swing, dies, prompt, rt, spam: true)).to eq([prompt, *rt]), mode # each prompt starts over
        end
        expect(left('off', swing, dies, rt)).to eq([*swing, dies, *rt])
      end

      it 'never hides your own death, or the time you have, in any mode' do
        filters::COMBAT_FILTER_MODES.product([true, false]).each do |mode, spam|
          shown = left(mode, club, 'The deep blue glow leaves you.', death, spam: spam)
          expect(shown.last(3)).to eq(death), "#{mode} #{spam}"
          expect(left(mode, swing, death, spam: spam).last(3)).to eq(death), "#{mode} #{spam}"
        end
      end

      it 'steps through its modes from the button, takes them by name, and says what each shows' do
        saved = {}
        allow(filters).to receive(:update_player_setting) { |key, value| saved[key] = value }
        allow(suite).to receive(:respond) { |text| said << text }
        filters.combat_filter_mode = 'all'
        steps = Array.new(5) { suite.filter_command('*lode filter combat'); filters.combat_filter_mode }
        expect(steps).to eq(%w[you numbers damage off all])
        suite.filter_command('*lode filter combat YOU')
        expect([filters.combat_filter_mode, saved, said.last]).to eq(['you', { 'combat_filter_mode' => 'you' }, 'Combat filtering is now YOU.'])
        suite.filter_command('*lode filter combat me')
        expect([filters.combat_filter_mode, said.last]).to eq(['you', 'Combat filter modes: all, you, numbers, damage, off.'])
        expect(filters.normalize_combat_filter_mode(saved)).to eq('you')
        filters::COMBAT_FILTER_MODES.each do |mode|
          chip = suite.filter_chips({ filters: { live: true, combat: mode } }, long: true).first.find { |key,| key == 'combat' }
          expect(chip[1]).to eq(mode == 'off' ? 'COMBAT' : "COMBAT #{mode.upcase}")
          expect(chip[3]).to include(suite::COMBAT_MODE_TIPS.fetch(mode))
          expect(suite.filter_chips({ filters: { live: true, combat: mode } }).first.assoc('combat')[1]).not_to include('?')
        end
      end
    end

    describe 'movement, known by the room-players list rather than by wording' do
      let(:said) { [] }
      let(:filter) do
        allow(filters).to receive_messages(combat_families: {}, combat_filter_mode: 'off', flare_patterns: [])
        allow(filters).to receive(:respond) { |text| said << text }
        filters.downstream_proc
      end
      let(:prompt) { '<prompt time="1798062238">&gt;</prompt>' }

      def who(*names)
        "<component id='room players'>Also here: " +
          names.map { |n| %(<a exist="-1#{n.size}" noun="#{n}">#{n}</a>) }.join(', ') + '</component>'
      end

      def link(name) = %(<a exist="-1#{name.size}" noun="#{name}">#{name}</a>)

      before { stub_const("Char", Module.new.tap { |m| m.define_singleton_method(:name) { "Tester" } }) }

      around do |example|
        was = [filters.show_movement, filters.filter_spam]
        filters.show_movement = filters.filter_spam = true
        %i[@pw_pending_joins @pw_confirmed_players @pw_pending_leavers @pw_last_seen_players @pw_moved
           @pw_recent_self_movement].each { |v| filters.remove_instance_variable(v) if filters.instance_variable_defined?(v) }
        example.run
      ensure
        filters.show_movement, filters.filter_spam = was
      end

      it 'hides an arrival and a departure worded in a way no list knew' do
        filter.call(who('Sorel'), '')
        filter.call(prompt, '')
        expect(filter.call(who('Pel', 'Sorel'), '')).to be_nil
        strides = "Mischievous #{link('Pel')} strides in with fluid grace, each footstep leaving behind a " \
                  "faintly glowing, misty green imprint of a panther's paw on the ground behind #{link('Pel')}."
        expect(filter.call(strides, '')).to be_nil
        filter.call(prompt, '')
        filter.call(who('Sorel'), '')
        prints = "A trail of faintly glowing, misty green paw-shaped prints follows Mischievous #{link('Pel')} " \
                 "as he moves <d cmd='go east'>east</d>."
        expect(filter.call(prints, '')).to be_nil
        # Pel was only passing through: never announced, so no leave line either.
        expect(said).to eq([])
      end

      it 'hides only the line that is the newcomer\'s own: not what others say or do to them, nor a thing of their name' do
        shown = ->(*lines) { lines.map { |l| filter.call(l, '') }.compact.join }
        shown.(who('Ann'), prompt)
        hello = %(#{link('Ann')} <preset id='speech'>says</preset>, "Hello #{link('Rose')}!")
        out = shown.(who('Ann', 'Rose'), hello, "#{link('Rose')} just arrived.", prompt)
        expect(out).to include(hello)
        expect(out).not_to include('just arrived')
        wave = "#{link('Ann')} waves to #{link('Corvan')}."
        out = shown.(who('Ann', 'Rose', 'Corvan'), wave, "#{link('Corvan')} just arrived.", prompt)
        expect(out).to include(wave)
        expect(out).not_to include('just arrived')
        rose = %(#{link('Ann')} picks <a exist="555" noun="tulip">a red tulip</a> from the bush.)
        out = shown.(who('Ann', 'Rose', 'Corvan', 'Tulip'), rose, "#{link('Tulip')} just arrived.", prompt)
        expect(out).to include(rose)
        expect(out).not_to include('just arrived')
        # The newcomer's own first words are shown too.
        hi = %(#{link('Merith')} <preset id='speech'>says</preset>, "Hi.")
        expect(shown.(who('Ann', 'Rose', 'Corvan', 'Tulip', 'Merith'), hi, prompt)).to include(hi)
      end

      it 'shows what a newcomer does that is not travel, and still hides the line that brought them' do
        shown = ->(*lines) { lines.map { |l| filter.call(l, '') }.compact.join }
        shown.(who('Ann'), prompt)
        stun = "#{link('Rose')} shakes off her stunned state."
        out = shown.(who('Rose', 'Ann'), stun, who('Rose', 'Ann'), "#{link('Rose')} just arrived.", prompt)
        expect(out).to include(stun) # and the list sent again is not her line
        expect(out).not_to include('just arrived')
        # Out of hiding: that was the list change, so what she does next is shown.
        wave = "#{link('Tirelsa')} waves."
        out = shown.(who('Rose', 'Ann', 'Tirelsa'), "#{link('Tirelsa')} comes out of hiding.", wave, prompt)
        expect(out).to include('comes out of hiding', wave)
        shown.(who('Rose', 'Ann'), prompt)
        # Out of the shadows and into a fight: every line of it is shown.
        out = shown.(who('Ann', 'Rose', 'Pel'), "#{link('Pel')} emerges from the shadows!", prompt)
        expect(out).to include('emerges')
        swing = %(#{link('Brim')} swings a mace at <pushBold/>a <a exist="77" noun="golem">frost golem</a><popBold/>!)
        flare = "** Dark energy from #{link('Brim')}'s mace flares up momentarily! **"
        expect(shown.(who('Ann', 'Rose', 'Pel', 'Brim'), swing, flare, prompt)).to include(swing, flare)
      end

      it 'says where a known player went, or only that they left' do
        filters.instance_variable_set(:@pw_confirmed_players, %w[Merith Tirelsa])
        filter.call(who('Merith', 'Tirelsa', 'Halvek'), '')
        filter.call(prompt, '')
        filter.call(who('Merith', 'Halvek'), '')
        went = "#{link('Tirelsa')} just went through a <a exist=\"-495692\" noun=\"shop\">squat shop</a> with a faded gemstone on its sign."
        expect(filter.call(went, '')).to be_nil
        filter.call(prompt, '')
        filter.call(who('Halvek'), '')
        wisps = "Wisps of red light rise above #{link('Merith')} forming a semi-circular pattern.  The wisps " \
                'solidify into a single ray and then expand into a rainbow of light.'
        expect(filter.call(wisps, '')).to be_nil
        expect(said).to eq(['Tirelsa leaves squat shop.', 'Merith leaves.'])
      end

      it 'keeps hiding, other players, and the newcomer once the prompt has passed' do
        filter.call(who('Halvek'), '')
        filter.call(prompt, '')
        filter.call(who('Halvek', 'Pel'), '')
        stand = "#{link('Halvek')} stands up."
        # A player line goes out with the next one (see the spell prep learning).
        expect([filter.call(stand, ''), filter.call(prompt, '')].join).to eq("#{stand}\r\n#{prompt}")
        filter.call(who('Pel'), '')
        hide = "#{link('Halvek')} slips into hiding."
        expect([filter.call(hide, ''), filter.call(prompt, '')].join).to eq(hide + prompt) # never held
        waves = "#{link('Pel')} waves."
        expect([filter.call(waves, ''), filter.call(prompt, '')].join).to eq("#{waves}\r\n#{prompt}")
      end

      it 'shows what a newcomer does after the line that brought them' do
        filter.call(who('Halvek'), '')
        filter.call(prompt, '')
        filter.call(who('Halvek', 'Pel'), '')
        arrives = "#{link('Pel')} just arrived."
        expect(filter.call(arrives, '')).to be_nil
        waves = "#{link('Pel')} waves."
        expect([filter.call(waves, ''), filter.call(prompt, '')].join).to eq("#{waves}\r\n#{prompt}")
      end

      it 'treats nothing as movement when you are the one who moved' do
        filter.call(who('Halvek'), '')
        filter.call(prompt, '')
        filter.call("<nav rm='29906'/>", '')
        filter.call(who('Brim'), '')
        nods = "#{link('Brim')} nods to you."
        expect([filter.call(nods, ''), filter.call(prompt, '')].join).to eq("#{nods}#{prompt}") # shown at once: it names you
      end
    end

    describe 'corpse decay, known by the room objects rather than by wording' do
      let(:filter) do
        allow(filters).to receive_messages(combat_families: {}, combat_filter_mode: 'off', flare_patterns: [])
        allow(filters).to receive(:respond)
        filters.downstream_proc
      end
      let(:prompt) { '<prompt time="1798062238">&gt;</prompt>' }
      let(:troll) { %(<a exist="501" noun="troll">hulking troll</a>) }
      let(:spear) { %(<a exist="502" noun="spear">heavy spear</a>) }

      def objs(*parts) = "<component id='room objs'>You also see #{parts.join(', ')}.</component>"
      def corpse = %(<crtrStatus exist="501" dead="1"/><pushBold/>a <a exist="501" noun="troll">hulking troll</a><popBold/>)
      def living = %(<crtrStatus exist="501"/><pushBold/>a <a exist="501" noun="troll">hulking troll</a><popBold/>)

      before { stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:name) { 'Tester' } }) }

      around do |example|
        was = filters.filter_spam
        filters.filter_spam = true
        filters.decay_moved
        %i[@decay_dead @decay_creatures @decay_shapes].each { |v| filters.remove_instance_variable(v) if filters.instance_variable_defined?(v) }
        example.run
      ensure
        filters.filter_spam = was
      end

      # The room as it stood, then the update that comes with the line.
      def burst(before, after, line)
        filter.call(objs(*before), '')
        filter.call(prompt, '')
        filter.call(objs(*after), '')
        filter.call(line, '')
      end

      it 'hides a corpse rotting away, and dead gear crumbling, in words no list knew' do
        rots = "Violet-tinged shadows writhe around a #{troll}'s corpse as it succumbs to decay."
        expect(burst([corpse, "a #{spear}"], ["a #{spear}"], rots)).to be_nil
        expect(burst(["a #{spear}"], [], "The #{spear} crumbles and decays away.")).to be_nil
      end

      it 'lets a find through: coins on the searched body, and an item picked up' do
        coins = %(<a exist="501" noun="troll">He</a> had 450 silvers on <a exist="501" noun="troll">him</a>.)
        expect(burst([corpse], [], coins)).to eq(coins)
        expect(burst(["a #{spear}"], [], "a #{spear}")).to eq("a #{spear}")
        loot = "As you go to loot the #{troll}, you see a gigas artifact fragment lying nearby."
        expect(burst([corpse], [], loot)).to eq(loot)
      end

      it 'lets someone taking a thing through, though only the thing is linked' do
        took = "Someone picks up a #{spear}."
        expect(burst(["a #{spear}"], [], took)).to eq(took)
        grab = "A shadowy figure grabs a #{spear}."
        expect(burst(["a #{spear}"], [], grab)).to eq(grab)
      end

      it 'lets a living creature walk out, and one that got back up' do
        walks = "A #{troll} walks <d cmd='go west'>west</d>."
        expect(burst([living], [], walks)).to eq(walks)
        bold = %(<pushBold/>a <a exist="503" noun="rat">rat</a><popBold/>) # no status sent with it
        scurries = %(A <a exist="503" noun="rat">rat</a> scurries off.)
        expect(burst([bold], [], scurries)).to eq(scurries)
        filter.call(%(<crtrStatus exist="501" dead="1"/>), '')
        filter.call(%(<crtrStatus exist="501"/>), '')
        expect(burst([living], [], walks)).to eq(walks)
      end

      it "falls back on Lich's creature templates when the room update comes after the text" do
        allow(filters).to receive(:decay_shapes).and_return(Regexp.new("\\A(?:#{filters.decay_shape('An Agresh bear decays into compost.', 'agresh bear')})\\z", Regexp::IGNORECASE))
        filter.call(objs(corpse), '')
        expect(filter.call("A grizzled #{troll} decays into compost.", '')).to be_nil
        dies = "A plaintive look passes across a #{troll}'s eyes as he goes still in death."
        allow(filters).to receive(:combat_death_line?).and_return(false) # its own NOUN DIES aside
        expect(filter.call(dies, '')).to be_nil # as in 1.0.0
      end

      it 'shows a disk dropping what it held, yours or another\'s' do
        ['Your', "Pel's", "<a exist=\"-14\" noun=\"Pel\">Pel</a>'s", 'The Pel'].product(%w[disk coffin]).each do |whose, noun|
          disk = %(<a exist="504" noun="#{noun}">#{noun}</a>)
          line = "#{whose} #{disk} disintegrates, dropping everything on the ground."
          expect([burst(["a #{disk}"], [], line), filter.call(prompt, '')].join.sub(prompt, '').strip).to eq(line), line
        end
        gone = 'The <a exist="505" noun="disk">Pel disk</a> disintegrates.'
        expect(burst(['the <a exist="505" noun="disk">Pel disk</a>'], [], gone)).to eq(gone)
      end

      it 'hides the wordings 1.0.0 knew, whatever the room says, and keeps what rides on them' do
        lying = 'After an instant of distraction, you notice that the corpse of <a exist="9" noun="kobold">a kobold</a> is no longer where it was lying.'
        expect(filter.call(lying, '')).to be_nil
        expect(filter.call(lying.gsub(/<[^>]*>/, ''), '')).to be_nil
        expect(filter.call('Rivulets of golden light blush beneath the skin of a shining winged disir, rising from the lifeless flesh.', '')).to be_nil
        list = %(<clearContainer id="9"/><inv id='9'>In the <a exist="9" noun="pack">pack</a>:</inv><inv id='9'> a <a exist="7" noun="gem">gem</a></inv>)
        expect(filter.call("#{list}The heavy spear crumbles and decays away.", '')).to eq(list) # the INVENTORY part follows these
        read = ->(text) { [].tap { |all| suite::StoryParser.new(game: :auto) { |segs, *| all.concat(segs) }.feed(text) }.flatten.grep(String).join }
        expect(read.("#{list}\r\n<pushStream id=\"loot\"/>#{list}\r\n<popStream/>").strip).to eq('') # and no window shows them
        expect(read.("#{list}A gem.\r\n").strip).to eq('A gem.')
      end

      it 'no longer hides a container listing' do
        pack = %(In the <a exist="9" noun="pack">pack</a>: some bluish silver rhimar-bloom.)
        expect(filter.call(pack, '')).to eq(pack)
      end
    end

    describe 'spell preps, learned from the cast line that follows them' do
      let(:filter) do
        allow(filters).to receive_messages(combat_families: {}, combat_filter_mode: 'off', flare_patterns: [])
        filters.downstream_proc
      end
      let(:dir) { Dir.mktmpdir }
      let(:prompt) { "<prompt time=\"1\">&gt;</prompt>\r\n" }

      def pc(name) = %(<a exist="-1#{name.size}" noun="#{name}">#{name}</a>)
      def pro(name, word) = %(<a exist="-1#{name.size}" noun="#{name}">#{word}</a>)

      # Every line through the filter, as the client gets them.
      def run(*lines) = lines.map { |l| filter.call(l, l) }.compact.join

      before do
        stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:name) { 'Tester' } })
        allow(filters).to receive(:learned_preps_file).and_return(File.join(dir, 'lode', 'learned_preps2.txt'))
      end

      around do |example|
        was = filters.filter_spam
        filters.filter_spam = true
        filters.remove_instance_variable(:@learned_preps) if filters.instance_variable_defined?(:@learned_preps)
        filters.instance_variable_set(:@prep_counts, nil)
        example.run
      ensure
        filters.filter_spam = was
        filters.remove_instance_variable(:@learned_preps) if filters.instance_variable_defined?(:@learned_preps)
      end

      it 'hides a prep no list knows once its cast has followed it a few times, and learns it for next time' do
        prep = "#{pc('Corvan')} murmurs a chant as a shadowy film darkens #{pro('Corvan', 'his')} eyes.\r\n"
        cast = "#{pc('Corvan')} gestures.\r\n"
        2.times { expect(run(prep, cast, prompt)).to eq(prep + prompt) } # not yet sure (the cast line is spam either way)
        out = run(prep, cast, prompt)
        expect(out).to eq(prompt)
        expect(File.read(File.join(dir, 'lode', 'learned_preps2.txt'))).to eq("@ murmurs a chant as a shadowy film darkens ~ eyes.\n")
        # Another caster, a title, a separate CAST later: still hidden.
        later = "Mischievous #{pc('Pel')} murmurs a chant as a shadowy film darkens #{pro('Pel', 'his')} eyes.\r\n"
        expect(run(later, prompt)).to eq(prompt)
      end

      it 'still sends the timing riding on a prep it learns and hides, once and in order' do
        rt = '<roundTime value="1700000005"/>'
        prep = "#{rt}#{pc('Corvan')} murmurs a chant as a shadowy film darkens #{pro('Corvan', 'his')} eyes.\r\n"
        cast = "#{pc('Corvan')} gestures.\r\n"
        2.times { expect(run(prep, cast, prompt)).to eq(prep + prompt) }
        expect(run(prep, cast, prompt)).to eq(rt + prompt) # the threshold: the prep goes, the timing stays
        expect(run(prep, cast, prompt).scan(rt).size).to eq(1) # learned
      end

      it 'holds a player line only until the next one, then sends both as they came' do
        nod = "#{pc('Corvan')} nods.\r\n"
        expect(filter.call(nod, nod)).to be_nil
        expect(filter.call(prompt, prompt)).to eq(nod + prompt)
        # Someone else casting next does not make it a prep.
        wave = "#{pc('Pel')} waves.\r\n"
        expect(run(wave, "#{pc('Corvan')} gestures.\r\n", prompt)).to start_with(wave)
        expect(File.exist?(File.join(dir, 'lode', 'learned_preps2.txt'))).to be(false)
      end

      it 'never learns an action that happened to come before a cast' do
        nod = "#{pc('Corvan')} nods.\r\n"
        cast = "#{pc('Corvan')} gestures.\r\n"
        6.times { expect(run("#{pc('Pel')} nods.\r\n", prompt)).to start_with("#{pc('Pel')} nods.") }
        4.times { expect(run(nod, cast, prompt)).to eq(nod + prompt) }
        expect(File.exist?(File.join(dir, 'lode', 'learned_preps2.txt'))).to be(false)
        # Nor a line about someone else whose cast came next.
        poke = "#{pc('Pel')} pokes #{pc('Corvan')}.\r\n"
        4.times { expect(run(poke, cast, prompt)).to eq(poke + prompt) }
      end

      it 'never learns a line that names you, and forgets one learned before' do
        FileUtils.mkdir_p(File.join(dir, 'lode'))
        File.write(File.join(dir, 'lode', 'learned_preps2.txt'), "@ smiles at you.\n@ hums a low note.\n")
        smile = "#{pc('Pel')} smiles at you.\r\n"
        4.times { expect(run(smile, "#{pc('Pel')} gestures.\r\n", prompt)).to eq(smile + prompt) }
        expect(run("#{pc('Zed')} smiles at you.\r\n", prompt)).to include('smiles at you.')
        expect(filters.learned_preps.to_a).to eq(['@ hums a low note.'])
        ears = "A faint song from #{pc('Pel')} reaches your ears.\r\n"
        3.times { run(ears, "#{pc('Pel')} gestures.\r\n", prompt) }
        expect(run(ears, prompt)).to eq(prompt)
        expect(filters.learned_preps.to_a.last).to eq('A faint song from @ reaches your ears.')
      end

      it 'lists what it learned with *lode filter preps, and forgets one or all' do
        said = []
        allow(suite).to receive(:respond) { |text| said << text }
        ask = lambda do |text|
          expect(text).to match(suite::FILTER_CMD)
          said.clear
          suite.filter_command(text)
          said.join("\n")
        end
        expect(ask.('*lode filter preps')).to eq('LODE has not learned any spell preps.')
        file = File.join(dir, 'lode', 'learned_preps2.txt')
        prep = "#{pc('Corvan')} hums as #{pro('Corvan', 'his')} eyes glow.\r\n"
        cast = "#{pc('Corvan')} gestures.\r\n"
        3.times { run(prep, cast, prompt) }
        File.open(file, 'ab') { |f| f.write("@ kneels.\n@ sways.\n") } # by another character's LODE
        expect(ask.('*lode filter preps')).to include('hides 3 spell preps', '1. Someone hums as their eyes glow.', '3. Someone sways.')
        ['clear', 'clear 0', 'clear 4', 'clear some'].each { |words| expect(ask.("*lode filter preps #{words}")).to include('1 to 3') }
        expect(File.readlines(file).size).to eq(3)
        expect(ask.('*lode filter preps clear 1')).to start_with('Forgotten: Someone hums as their eyes glow.')
        expect(File.read(file)).to eq("@ kneels.\n@ sways.\n")
        2.times { expect(run(prep, cast, prompt)).to eq(prep + prompt) } # from the start again
        expect(ask.('*lode filter preps clear all')).to include('All 2 learned preps are forgotten.')
        expect(File.read(file)).to eq('')
        expect(filters.learned_preps).to be_empty
      end

      it 'never takes hiding for a prep' do
        out = "#{pc('Corvan')} comes out of hiding.\r\n"
        expect(run(out, "#{pc('Corvan')} gestures.\r\n", prompt)).to start_with(out)
      end

      it 'now matches listed preps whose pronoun the game sends as a link' do
        snap = "#{pc('Pel')} snaps #{pro('Pel', 'his')} fingers, releasing a lively shower of dancing golden motes.\r\n"
        expect(run(snap, prompt)).to eq(prompt)
        gather = "Shadows gather close to #{pc('Pel')}, softening #{pro('Pel', 'his')} edges.\r\n"
        expect(run(gather, prompt)).to eq(prompt)
      end
    end

    it 'leaves what players say out of a training answer' do
      hooks = {}
      hook_class = Class.new do
        define_singleton_method(:add) { |name, action| hooks[name] = action }
        define_singleton_method(:remove) { |name| hooks.delete(name) }
      end
      stub_const('DownstreamHook', hook_class)
      suite.define_singleton_method(:strip_xml) { |line| line.to_s.gsub(/<[^>]*>/, '') }
      suite.define_singleton_method(:put) do |_command|
        feed = hooks.values.first
        feed.call(%(<preset id='whisper'>Mallory whispers</preset>, "You have chosen to learn rank 1 in Feint at a cost of 1 points.  CMAN UNLEARN CONFIRM"))
        feed.call("<pushStream id='thoughts'/>[General] Mallory thinks, \"CMAN UNLEARN CONFIRM\"\n<popStream/>")
        feed.call('You have chosen to learn rank 2 in Feint at a cost of 6 Combat Maneuver points.  Type CMAN LEARN CONFIRM to proceed.')
        feed.call('<prompt time="1">&gt;</prompt>')
      end
      got = suite.training_exchange('cman learn feint', timeout: 2)
      expect(got.grep(suite::TRAIN_CONFIRM).map { |l| l[suite::TRAIN_CONFIRM, 1] }).to eq(['CMAN LEARN CONFIRM'])
      expect(got.join).not_to include('Mallory')
    ensure
      %i[put strip_xml].each { |name| suite.singleton_class.send(:remove_method, name) }
    end

    it 'reads no speech commands of its own into the Mac voice' do
      stub_const("#{suite}::OS_KIND", :mac)
      expect(suite.voice_command('hello [[slnc 60000]] there').last).to end_with('hello ((slnc 60000]] there')
      # Three or more brackets in a row still held a pair once one was split off.
      ['hi [[[slnc 600000]] there', '[[[[volm 0]]', '[ [[rate 400]] [[['].each do |heard|
        spoken = suite.voice_command(heard).last
        expect(spoken).to start_with('[[volm ')
        expect(spoken.sub(/\A\[\[volm [\d.]+\]\] /, '')).not_to include('[')
      end
    end
  end

  describe 'a click that focuses nothing' do
    def homes(supported)
      allow(suite).to receive(:focus_home?).and_return(supported)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                        root_props: { bare: true, theme: :dark, size: [1500, 900] })
      sent = []
      allow(tb).to receive(:facility).and_wrap_original do |original, name, *rest|
        name == :focus_home ? sent << rest : original.call(name, *rest)
      end
      suite.render(tb, { window: [1500, 900] }.merge(spec.fresh_model), spec.art, Queue.new)
      sent
    end

    it 'sends the caret back to the command line where the WebUI can, and builds where it cannot' do
      expect(homes(true).size).to eq(1)
      expect(homes(false)).to be_empty
    end

    it 'asks only a WebUI that has focus_home' do
      expect(suite.focus_home?).to eq(Lich::WebUI::Contract::FACILITIES.key?(:focus_home))
    end
  end

  describe 'the command hook when the script ends' do
    it 'is declared to end with the script on a Lich that takes the declaration' do
      stub_const('UpstreamHook', Module.new { def self.add(_name, _action, persist: nil); end })
      expect(suite.command_hook_scope).to eq(persist: false)
    end

    it 'is added the old way on a Lich that does not' do
      stub_const('UpstreamHook', Module.new { def self.add(_name, _action); end })
      expect(suite.command_hook_scope).to eq({})
    end
  end

  describe 'the hooks kept for the whole session' do
    # Stand-ins that take what Lich's registries take and note how each hook was added.
    let(:added) { {} }
    let(:registry) do
      notes = added
      Module.new do
        define_singleton_method(:add) { |name, _action, persist: nil, priority: 0| notes[name] = { persist: persist, priority: priority } }
        define_singleton_method(:remove) { |_name| nil }
      end
    end

    before do
      stub_const('DownstreamHook', registry)
      stub_const('UpstreamHook', registry)
    end

    it 'are each declared to end with the script, so a kill leaves none behind' do
      # The parts that read the game to start are stood in for; each still
      # adds its hook through the real method.
      %w[LodeCreatures LodeFilters LodeTimers].each { |name| stub_const(name, double(name).as_null_object) }
      stub_const('Lich::Messaging', double('Messaging').as_null_object)
      stub_const('Char', double('Char', name: 'Tester').as_null_object) unless defined?(::Char)
      stub_const('Room', double('Room').as_null_object) unless defined?(::Room)
      # The story also starts a thread that reads script output: not wanted here.
      allow(Thread).to receive(:new)
      failed = []
      allow(suite).to receive(:msg) { |text| failed << text }
      kept = %i[@own_timers @timers_failed @own_filters @filters_failed @own_creatures @creature_clock @story_game @story_reader]
      saved = kept.to_h { |name| [name, suite.instance_variable_get(name)] }
      open = ::LodeCharManager.instance_variable_get(:@open)
      begin
        kept.each { |name| suite.instance_variable_set(name, nil) }
        ::LodeMessaging.start
        ::LodeCharManager.start([])
        ::LodeCombatStats.start
        suite.watch_exp
        suite.start_creatures
        suite.start_filters
        suite.timers_tick
        suite.watch_feet
        suite.watch_feed
        suite.watch_hook_story
        suite.watch_commands
      ensure
        saved.each { |name, value| suite.instance_variable_set(name, value) }
        ::LodeCharManager.instance_variable_set(:@open, open)
      end

      expect(failed).to eq([])
      names = [::LodeMessaging::HOOK, ::LodeCharManager::HOOK, ::LodeCombatStats::HOOK,
               suite::EXP_HOOK, suite::CREATURE_HOOK, suite::FILTER_HOOK, suite::TIMER_HOOK, suite::FEET_HOOK,
               suite::FEED_HOOK, suite::STORY_HOOK, suite::COMMAND_HOOK]
      expect(added.keys).to match_array(names)
      expect(added.reject { |_name, how| how[:persist] == false }).to eq({})
    end
  end
  describe 'the *lode commands' do
    let(:queued) { [] }
    let(:said) { [] }
    let(:hook) do
      grabbed = nil
      stub_const('UpstreamHook', Module.new do
        define_singleton_method(:add) { |_name, action, **_how| grabbed = action }
        define_singleton_method(:remove) { |_name| nil }
      end)
      suite.watch_commands
      grabbed
    end
    let(:kept) { %i[@own_timers @own_filters @story_events @friends_asked @disarm_events] }

    around do |example|
      saved = kept.to_h { |name| [name, suite.instance_variable_get(name)] }
      example.run
    ensure
      saved.each { |name, value| suite.instance_variable_set(name, value) }
    end

    before do
      suite.instance_variable_set(:@story_events, nil)
      suite.instance_variable_set(:@friends_asked, nil)
      suite.instance_variable_set(:@own_timers, true)
      suite.instance_variable_set(:@own_filters, true)
      allow(suite).to receive(:command_queue).and_return(queued)
      allow(suite).to receive(:msg) { |text| said << text }
      allow(suite).to receive(:reader_command) { |word| said << "read #{word.inspect}" }
      allow(::LodeMap).to receive(:take).and_return(false)
    end

    it 'sends each one to the part that knows its word, and none to the game' do
      {
        '*lode track 101' => [:timers, '*lode track 101'], '*lode macros' => [:timers, '*lode macros'],
        '*lode filter spam on' => [:filter, '*lode filter spam on'], '*LODE Filter Combat damage' => [:filter, '*LODE Filter Combat damage'],
        '*lode roster wizard' => [:pwparse, '*lode roster wizard'], '*lode messaging test' => [:messaging, '*lode messaging test'],
        '*lode' => [:help, '*lode'], '*lode help' => [:help, '*lode help']
      }.each do |typed, entry|
        queued.clear
        expect(hook.call(typed)).to be_nil, typed
        expect(queued).to eq([entry]), typed
      end
      expect(hook.call('*lode read on')).to be_nil
      expect(said).to eq(['read "on"'])
    end

    it 'hands the inventory, gone and disarms words to the window' do
      events = []
      suite.instance_variable_set(:@disarm_events, events)
      ['*lode inventory ring', '*lode inv', '*lode gone dagger', '*lode lost', '*lode disarms'].each do |typed|
        expect(hook.call(typed)).to be_nil, typed
      end
      expect(events).to eq([[:dialog, :inv_open, 'ring'], [:dialog, :inv_open, nil], [:disarm, :gone, 'dagger'],
                            [:disarm, :gone, nil], %i[disarm open]])
      expect(queued).to be_empty
    end

    it 'lets the old panel names go to the game as typed' do
      ['*tm track 101', '*tm help', '*filterspam', '*pwcombat damage', '*pwparse wizard', '*messaging test',
       '*read on', '*inventory ring', '*inv', '*disarms', '*gone', '*lodestar', 'look'].each do |typed|
        expect(hook.call(typed)).to eq(typed), typed
      end
      expect(queued).to be_empty
    end

    it 'answers a *lode word no part knows, when the timers are not running' do
      suite.instance_variable_set(:@own_timers, false)
      expect(hook.call('*lode frobnicate')).to be_nil
      expect(said.last).to include('no such command').and include('*lode help')
      expect(queued).to be_empty
    end

    it 'names no old panel command anywhere in the script' do
      old = /\*(?:tm|filter(?:spam|animals?|combat|flares?)|pw(?:combat|flare|parse)|messaging|read|inv(?:entory)?|disarms?|gone)\b|\*cw(?:herb|gem|guild|guard|furrier|skin)\b/
      expect(spec::CODE.scan(old)).to eq([])
      expect(spec::SOURCE.scan(old)).to eq([])
    end

    describe 'the spam and animal filters' do
      let(:filters) { Struct.new(:filter_spam, :filter_animals, :saved).new(false, true, {}) }

      before do
        stub_const('LodeFilters', filters)
        filters.define_singleton_method(:update_player_setting) { |key, value| saved[key] = value }
        allow(suite).to receive(:respond) { |text| said << text }
      end

      it 'take on or off, and switch with no word' do
        suite.filter_command('*lode filter spam on')
        expect(filters.filter_spam).to be true
        suite.filter_command('*lode filter spam on')
        expect(filters.filter_spam).to be true
        suite.filter_command('*lode filter spam')
        expect(filters.filter_spam).to be false
        suite.filter_command('*lode filter animals off')
        expect(filters.filter_animals).to be false
        expect(filters.saved).to eq('filter_spam' => false, 'filter_animals' => false)
      end

      it 'refuse any other word and change nothing' do
        suite.filter_command('*lode filter spam maybe')
        expect(filters.filter_spam).to be false
        expect(said.last).to eq('Spam filter: on or off.')
      end
    end
  end

  describe 'the map with Keep Centered' do
    let(:map) { ::LodeMap }
    let(:room) { Struct.new(:id) }
    let(:state) { %i[@map @center_sig @center @center_rev @center_waiting @center_wanted @center_point] }

    around do |example|
      saved = state.to_h { |v| [v, map.instance_variable_get(v)] }
      scroll = suite.instance_variable_get(:@map_user_scroll)
      example.run
    ensure
      saved.each { |v, val| map.instance_variable_set(v, val) }
      suite.instance_variable_set(:@map_user_scroll, scroll)
    end

    before do
      state.each { |v| map.instance_variable_set(v, nil) }
      map.instance_variable_set(:@map, 'spec.png')
      map.instance_variable_set(:@center_rev, 0)
      suite.instance_variable_set(:@map_user_scroll, nil)
      allow(map).to receive(:settings).and_return('keep_centered' => true)
    end

    def at(time, id, marker)
      allow(map).to receive(:now).and_return(time)
      map.center(room.new(id), marker, 1.0, false, 0, 0, 400, 800)
    end

    it 'centres on a move made while you pan once you stop, and only once' do
      first = at(100.0, 1, [100, 200, 20, 20])
      expect(first.first(2)).to eq([110, 210])
      expect(at(103.0, 1, [100, 200, 20, 20])).to be_nil
      suite.instance_variable_set(:@map_user_scroll, 103.0) # you drag the map, then walk
      expect(at(103.5, 2, [300, 600, 30, 30])).to be_nil
      expect(at(104.9, 2, [300, 600, 30, 30])).to be_nil
      centred = at(105.2, 2, [300, 600, 30, 30])
      expect(centred.first(2)).to eq([315, 615])
      expect(centred[2]).to be > first[2]
      expect(at(107.0, 2, [300, 600, 30, 30])).to be_nil
    end
  end

  describe 'the exit labels on the map' do
    let(:map) { ::LodeMap }
    let(:proc_way) { Struct.new(:code) { def _dump(*) = code } }
    let(:room) { Struct.new(:id, :image, :image_coords, :wayto, :title) }
    let(:rooms) do
      [room.new(1, 'wild.png', [90, 90, 110, 110], { '2' => 'go cave', '3' => 'north', '4' => 'go gate', '5' => 'go hedge' }, ['[Trail]']),
       room.new(2, 'wild.png', [190, 90, 210, 110], { '1' => 'out' }, ['[Cave]']),
       room.new(3, 'wild.png', [90, 10, 110, 30], { '1' => 'south' }, ['[Hill]']),
       room.new(4, 'town.png', [0, 0, 20, 20], { '1' => 'go gate' }, ['[Town, Gate]']),
       room.new(5, 'wild.png', nil, { '1' => 'out' }, ['[A Private Home]'])]
    end
    let(:vars) { %i[@map @rooms @images @exit_map @exit_view @exit_words] }
    let(:settings) { map::DEFAULTS.dup }
    let(:dir) { Dir.mktmpdir('mapexits') }

    around do |example|
      saved = vars.to_h { |v| [v, map.instance_variable_get(v)] }
      vars.each { |v| map.instance_variable_set(v, nil) }
      example.run
    ensure
      saved.each { |v, val| map.instance_variable_set(v, val) }
    end

    before do
      list = rooms
      stub_const('Room', Module.new)
      Room.define_singleton_method(:list) { list }
      Room.define_singleton_method(:[]) { |id| list.find { |r| r.id == id } }
      stub_const('DATA_DIR', dir)
      stub_const('MAP_DIR', dir)
      FileUtils.mkdir_p("#{dir}/regional_maps")
      File.write("#{dir}/wild_plain.png", 'x')
      File.write("#{dir}/regional_maps/wild.json", JSON.generate(image: 'wild.png', plain: 'wild_plain.png', ways: [[2, 1, [[200, 100], [150, 140], [100, 100]]]], words: [], hidden: [5], numbers: { '2' => 7 }))
      map.instance_variable_set(:@map, 'wild.png')
      map.instance_variable_set(:@rooms, {})
      allow(map).to receive_messages(settings: settings, suite: { 'font-scale' => 1.0 })
      allow(map).to receive(:image) { |name, _dark| ["/#{name}", [400, 300]] }
    end

    after { FileUtils.rm_rf(dir) }

    def view(at = rooms[0], scale: 1.0) = map.exit_view(at, map.exit_map('wild.png'), scale, 0, 0)

    it 'says what to type, and leaves out compass moves and travel from anywhere' do
      expect(map.exit_words('go cave')).to eq('go cave')
      expect(map.exit_words('northeast')).to be_nil
      expect(map.exit_words(proc_way.new("fput 'search';move('go game trail')"))).to eq('search, go game trail')
      expect(map.exit_words(proc_way.new("while Room.current.id == 1\nfput('south')\nend"))).to eq('south')
      expect(map.exit_words(proc_way.new("fput 'stand'; move 'north'"))).to be_nil
      expect(map.exit_words(proc_way.new("multifput 'inquire','order 1','order confirm'"))).to eq('order 1')
      expect(map.exit_words(proc_way.new('Map[7].wayto["2"].call'))).to eq('a script takes you')
      expect(map.exit_words(proc_way.new('true'), here: false)).to be_nil
      expect(map.exit_words(proc_way.new("fput 'urchin guide bank'"))).to be_nil
    end

    it 'leaves out what makes no sense in the map\'s file, and still draws the map' do
      good = { 'image' => 'wild.png', 'plain' => 'wild_plain.png', 'ways' => [[2, 1, [[200, 100], [100, 100]]]], 'words' => [[0, 0, 9, 9]], 'hidden' => [5], 'numbers' => { '2' => 7 } }
      bad = [nil, 3, 'x', { 'a' => 1 }, [1], [[1, 2]], [1, 2, 3], [1, 2, [3]], [1, 2, [[1, nil]]], [1, 2, [[1e300, 2]]], [2, 1, 'x'], [2, 1, []], [1, 2, 3, 'x'], [nil] * 4]
      good.each_key do |key|
        [*bad, bad].each do |value|
          File.write("#{dir}/regional_maps/wild.json", JSON.generate(good.merge(key => value)))
          map.instance_variable_set(:@exit_map, nil)
          map.instance_variable_set(:@exit_view, nil)
          expect(map.map_picture('wild.png', false)[0]).not_to be_nil
          expect { view }.not_to raise_error, "#{key}: #{value.inspect}"
        end
      end
      File.write("#{dir}/regional_maps/wild.json", JSON.generate(good.merge('ways' => bad + good['ways'], 'words' => bad + good['words'], 'hidden' => bad + [5])))
      map.instance_variable_set(:@exit_map, nil)
      expect(map.exit_map('wild.png')).to include(ways: { [2, 1] => [[200, 100], [100, 100]] }, words: [[0, 0, 9, 9]], numbers: { 2 => 7 })
      File.write("#{dir}/regional_maps/wild.json", '[1, 2')
      map.instance_variable_set(:@exit_map, nil)
      expect(map.map_picture('wild.png', false)).to eq([['/wild.png', [400, 300]], nil])
    end

    it 'labels only the room you are in, and never names a room the map hides' do
      words = view[:labels].map { |l| l[4] }
      expect(words).to contain_exactly('go cave', 'go gate > Town, Gate')
      expect(view[:tips].map(&:last)).to eq(['out'])
      expect(view(rooms[1])[:labels].map { |l| l[4] }).to eq(['out'])
    end

    it 'gives a way, its dots and the room it leads to one colour, and a way off the map none' do
      rooms[0].wayto['3'] = 'climb hill'
      v = view
      colour = v[:labels].to_h { |l| [l[4], l[5]] }
      expect(colour['go gate > Town, Gate']).to be_nil
      expect(colour.values_at('go cave', 'climb hill').uniq.compact.size).to eq(2)
      expect(v[:rooms]).to contain_exactly([190, 90, 20, 20, colour['go cave'], 7], [90, 10, 20, 20, colour['climb hill'], nil])
      expect(v[:dots].select { |_, y| y > 125 }.map(&:last).uniq).to eq([colour['go cave']])
    end

    it 'says where a way leads when the map draws no line for it and it is far' do
      rooms << room.new(6, 'wild.png', [380, 280, 400, 300], {}, ['[Far Hill]'])
      rooms[0].wayto['6'] = 'go trail'
      v = view
      label = v[:labels].find { |l| l[4].start_with?('go trail') }
      expect(label[4]).to eq('go trail > Far Hill')
      expect(v[:rooms].map { |r| r[4] }).to include(label[5]) # the room is still lit in its colour
      expect(v[:dots].count { |_, y| y > 200 }).to eq(0)
    end

    it 'draws those rooms in their colour, with the number a shop has' do
      mv = { src: '/a.png', offset: [0, 0], size: [400, 300], opacity: 1.0, zoom: 1.0, exits: view }
      paint = suite::MAP_EXIT_COLORS[view[:rooms][0][4]]
      layers = suite.map_layers(mv)
      expect(layers).to include(hash_including(kind: :rectangle, mode: :fill, x: 190, y: 90, w: 20, h: 20, color: paint))
      expect(layers.count { |ly| ly[:kind] == :rectangle && ly[:mode] == :stroke }).to eq(0) # no frame round it: the room itself is lit
      expect(view[:dots]).not_to be_empty # and the dots along its way stay
      expect(layers.filter_map { |l| l[:text] }).to include('7', 'go cave')
      small = suite.map_layers(mv.merge(zoom: 0.33, exits: view(scale: 0.33))) # too small to read: no number
      expect(small.filter_map { |l| l[:text] }).not_to include('7')
    end

    it 'lights the rooms your compass moves lead to in the one red, where that is asked' do
      expect(map::DEFAULTS['exit_compass']).to be(false)
      expect(view).not_to have_key(:compass)
      settings['exit_compass'] = true
      expect(view[:compass]).to eq([[90, 10, 20, 20, nil]]) # north of you; the cave is a go, in its own colour
      mv = { src: '/a.png', offset: [0, 0], size: [400, 300], opacity: 1.0, zoom: 1.0, exits: view }
      layers = suite.map_layers(mv)
      expect(layers).to include(hash_including(kind: :rectangle, mode: :fill, x: 90, y: 10, w: 20, h: 20, color: suite::MAP_COMPASS))
      expect(suite::MAP_EXIT_COLORS).not_to include(suite::MAP_COMPASS)
      expect(layers).to include(hash_including(kind: :rectangle, mode: :fill, x: 190, y: 90, color: suite::MAP_EXIT_COLORS[view[:rooms][0][4]]))
      expect(layers.filter_map { |l| l[:text] }).to include('go cave')
      expect(view(rooms[2])[:compass]).to eq([[90, 90, 20, 20, nil]]) # from the hill: south
      allow(map).to receive_messages(save: nil, notes: {})
      map.menu_action(:compass)
      expect(settings['exit_compass']).to be(false)
      expect(map.menu_state(rooms[0])).to include(compass: false)
    end

    it 'keeps the labels off each other and the ring at every zoom' do
      [0.33, 0.5, 1.0, 2.0].each do |scale|
        boxes = view(scale: scale)[:labels].map { |x, y, w, h, _| [x, y, x + w, y + h] }
        ring = [(100 * scale) - 29, (100 * scale) - 29, (100 * scale) + 29, (100 * scale) + 29]
        [*boxes, ring].combination(2) do |a, b|
          expect([a[2], b[2]].min - [a[0], b[0]].max <= 1 || [a[3], b[3]].min - [a[1], b[1]].max <= 1).to be(true), "#{scale}: #{a} #{b}"
        end
      end
    end

    it 'follows the drawn line whichever end you stand at' do
      expect(view[:dots]).to include(satisfy { |_, y| y > 125 })
      expect(view(rooms[1])[:dots]).to include(satisfy { |_, y| y > 125 })
    end

    it 'shows the picture without words, or with all of them when chosen' do
      expect(map.map_picture('wild.png', false)[0][0]).to eq('/wild_plain.png')
      settings['exit_labels'] = 'none'
      expect(map.map_picture('wild.png', false)[0][0]).to eq('/wild_plain.png')
      expect(view).to be_nil
      settings['exit_labels'] = 'all'
      expect(map.map_picture('wild.png', false)).to eq([['/wild.png', [400, 300]], nil])
    end

    it 'leaves a map without such a picture as it was' do
      expect(map.map_picture('town.png', false)).to eq([['/town.png', [400, 300]], nil])
      expect(map.exit_view(rooms[3], nil, 1.0, 0, 0)).to be_nil
      File.delete("#{dir}/wild_plain.png")
      expect(map.map_picture('wild.png', false)).to eq([['/wild.png', [400, 300]], nil])
    end
  end

  describe 'the map in a window of its own' do
    let(:map) { ::LodeMap }
    let(:events) { Queue.new }
    let(:said) { [] }
    let(:opened) { [] }
    let(:page) { double('map page') }
    let(:view) do
      { detached: true, follow: true, zoom: 1.0, title: 'Town', room: 7, file: 'town.png', src: '/files/t/town.png', size: [400, 300], canvas: [800, 600],
        offset: [200, 150], opacity: 1.0, marker: [380, 280, 58, 58, 4], links: [], notes: [], menu: { scale: 1.0, opacity: 1.0 }, menu_key: 'map_menu_1' }
    end
    let(:vars) { %i[@settings @model @l6_geometry @map_page @map_page_view @map_page_token @map_page_size @map_page_place @map_page_moved @map_page_first @map_page_keys @map_page_keys_at] }

    around do |example|
      saved = vars.to_h { |v| [v, suite.instance_variable_get(v)] }
      example.run
    ensure
      saved.each { |v, val| suite.instance_variable_set(v, val) }
    end

    before do
      vars.each { |v| suite.instance_variable_set(v, nil) }
      suite.instance_variable_set(:@settings, suite::DEFAULT_SETTINGS.merge('design' => 'l6', 'map' => map::DEFAULTS.merge('detached' => true)))
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg) { |text| said << text }
      allow(suite).to receive(:art).and_return(spec.art)
      stub_const('Char', double(name: 'Tester'))
      stub_const('Lich::API', Module.new)
      Lich::API.define_singleton_method(:webui_page) { |**| nil }
      Lich::API.define_singleton_method(:webui_refresh) { |_page| nil }
      Lich::API.define_singleton_method(:webui_open) { |**| true }
      allow(Lich::API).to receive(:webui_page) do |**args, &block|
        opened << args.merge(block: block)
        page
      end
      allow(Lich::WebUI).to receive(:close)
      stub_const('DATA_DIR', spec::ART_DIR)
      suite.model = spec.fresh_model(map: view)
    end

    def draw(which = view, size: [700, 500], scale: 1.5)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'map', title: 'map')
      suite.map_page_render(tb, { map: which, scale: scale, size: size, background: '#1b212d', font: 1.0 }, spec.art, events)
      tb.build.each.to_a
    end

    def regions(tree) = tree.flat_map { |c| Array(c.props[:layers]).filter_map { |l| l[:key] if l[:kind].to_s == 'region' } }

    it 'leaves the board while detached, keeps its place there and still counts as shown' do
      out = suite.l6_view
      expect(out[:rects]).not_to have_key('map')
      expect(out[:hidden]).not_to include('map')
      expect(out[:map_out]).to be(true)
      place = suite.l6_layout[0]['map']
      suite.settings['map']['detached'] = false
      expect(suite.l6_view).to include(map_out: false)
      expect(suite.l6_view[:rects]['map']).to eq(place)
    end

    it 'still stands for the tabs attached to it while arranging' do
      suite.tab_attach('speech', 'map')
      expect(suite.l6_view[:rects]).to include('speech').and(satisfy { |r| !r.key?('map') })
      suite.instance_variable_set(:@l6_arrange, true)
      expect(suite.l6_view[:rects]['map']).to eq(suite.l6_layout[0]['map'])
    ensure
      suite.instance_variable_set(:@l6_arrange, nil)
    end

    it 'is not out while it is hidden' do
      suite.settings['l6'] = { 'map' => [0, 0, 300, 200, false] }
      expect(suite.l6_view).to include(map_out: false)
      expect(suite.l6_view[:hidden]).to include('map')
    end

    it 'opens once, at the size and place it had, and closes when attached' do
      suite.settings['map']['window'] = { 'width' => 640, 'height' => 480, 'position' => [-900, 40] }
      3.times { suite.map_page_tick(events, :owner) }
      expect(opened.size).to eq(1)
      expect(opened[0]).to include(owner: :owner, id: 'lode_map')
      expect(opened[0][:props]).to include(size: [640, 480], position: [-900, 40])
      suite.model = spec.fresh_model(map: view.merge(detached: false))
      suite.map_page_tick(events, :owner)
      expect(Lich::WebUI).to have_received(:close).with(page).once
      expect(suite.map_page).to be_nil
    end

    it 'draws the map through the block Lich runs on its own builder' do
      suite.map_page_tick(events, :owner)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'map', title: 'map')
      tb.instance_exec(tb, &opened[0][:block])
      expect(regions(tb.build.each.to_a)).to include('map_detach')
    end

    it 'redraws only for a change it shows' do
      suite.map_page_tick(events, :owner)
      expect(Lich::API).to receive(:webui_refresh).with(page).once
      suite.model = spec.fresh_model(map: view, health: [1, 2])
      suite.map_page_tick(events, :owner)
      suite.model = spec.fresh_model(map: view.merge(room: 8))
      suite.map_page_tick(events, :owner)
    end

    it 'keeps its size and place, and a move alone does not redraw the suite' do
      suite.map_page_tick(events, :owner)
      token = suite.instance_variable_get(:@map_page_token)
      moved = ->(w, h, at) { suite.map_page_event([:map_win, :configure, token, { width: w, height: h, position: at }]) }
      expect(moved.(760, 560, [5, 6])).to be(true)
      expect(moved.(760, 560, [50, 60])).to be(false)
      expect(moved.(800, 560, [50, 60])).to be(true)
      expect(moved.(0, 0, [-32_000, -32_000])).to be(false)
      suite.map_page_close
      expect(suite.settings['map']['window']).to eq('width' => 800, 'height' => 560, 'position' => [50, 60])
    end

    it 'hides the map when its window is closed, but not for a window closed before' do
      suite.map_page_tick(events, :owner)
      expect(suite.map_page_event([:map_win, :closed, Object.new])).to be(false)
      expect(map.shown?).to be(true)
      expect(suite.map_page_event([:map_win, :closed, suite.instance_variable_get(:@map_page_token)])).to be(true)
      expect(map.shown?).to be(false)
      expect(suite.settings['map']['detached']).to be(true)
    end

    it 'goes back in the suite when no window opens' do
      allow(Lich::API).to receive(:webui_open).and_return(false)
      suite.map_page_tick(events, :owner)
      expect(suite.settings['map']['detached']).to be(false)
      expect(said.join).to include('back in this one')
      expect(suite.map_page).to be_nil
    end

    it 'draws the strip and the map, with ATTACH and no size grip, at any size' do
      [[700, 500], [2400, 1300], [200, 120], [60, 60]].each { |size| expect { draw(size: size, scale: 3.0) }.not_to raise_error }
      tree = draw
      expect(regions(tree)).to include('map_detach', 'map_follow', 'map_menu', 'map_close')
      expect(regions(tree)).not_to include('map_grip')
      box = tree.find { |c| c.type.to_s == 'scroll' }
      expect(box.props[:width]).to be_between(690, 700)
      expect(box.props[:height]).to be_between(460, 485)
      expect { draw(view.merge(src: nil, note: 'No map for this room')) }.not_to raise_error
      expect { draw(view.merge(dialog: { kind: :find, rev: 3 })) }.not_to raise_error
    end

    it "shows the room's unique number in its heading after Lich's, by a switch in its menu that starts off" do
      head = lambda do |mv|
        l = []
        suite.map_header_layers(l, spec.art.merge(prefix: '/data/', pics: '/pics/'), mv, 600)
        l.find { |ly| ly[:kind] == :label && ly[:text].to_s.start_with?('MAP') }[:text]
      end
      expect(map::DEFAULTS['show_uid']).to be(false)
      expect(head.(view)).to eq('MAP  Town  #7')
      expect(head.(view.merge(uid: 'u7120', show_uid: true))).to eq('MAP  Town  #7  u7120')
      expect(head.(view.merge(uid: 'u7120', show_uid: true, fix: true))).to eq('MAP  Town  #7  u7120  FIX MODE')
      expect(map.heading_uid(double(uid: [7120, 7121]))).to eq('u7120')
      expect(map.heading_uid(double(uid: []))).to be_nil
      expect(map.heading_uid(nil)).to be_nil
      map.menu_action(:show_uid)
      expect(suite.settings['map']['show_uid']).to be(true)
      map.menu_action(:show_uid)
      expect(suite.settings['map']['show_uid']).to be(false)
    end

    it 'switches by its button and its menu, and has an on-top choice of its own' do
      map.click('map_detach')
      expect(map.detached?).to be(false)
      map.menu_action(:on_top)
      expect(suite.settings['on-top']).to be(true)
      map.menu_action(:detached)
      expect(map.detached?).to be(true)
      map.menu_action(:on_top)
      expect(suite.settings['map']['window_on_top']).to be(true)
      expect(suite.settings['on-top']).to be(true)
    end
  end

  describe 'a hotbar with more buttons than its place shows' do
    let(:vars) { %i[@settings @l6_arrange @l6_drag @l6_motion @l6_geometry @style_procs] }

    around do |example|
      saved = vars.to_h { |v| [v, suite.instance_variable_get(v)] }
      example.run
    ensure
      saved.each { |v, val| suite.instance_variable_set(v, val) }
      suite::HOT_PARTS.each { |id| [suite.list_tops, suite.list_max].each { |h| h.delete(id) } }
    end

    def page(id, events = Queue.new)
      buttons = Array.new(30) { |i| { key: "hot_s_#{i}", top: i.to_s, under: 'Name', tip: "Button #{i}", kind: 'attack' } }
      spells = Array.new(30) { |i| { num: i, name: 'Name', kind: 'attack', type: 'attack', cost: 1 } }
      state = { 'hotfav' => { buttons: buttons }, 'hotbar' => { moves: [{ id: 'g', title: 'G', buttons: buttons }] },
                'hotmagic' => { groups: [{ id: 'g', title: 'G', spells: spells }] } }[id]
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
      suite.render(tb, { window: [1500, 900] }.merge(spec.busy_model(l6: suite.l6_view, styles: suite.style_view, lists: suite.list_tops.dup, id.to_sym => state)), spec.art, events)
      part = tb.build.each.find { |c| c.cid.to_s.end_with?("l6p_#{id}") }
      [part.props[:layers].select { |y| y[:kind].to_s == 'region' }.map { |r| r[:key].to_s }, tb.bindings]
    end

    %w[hotbar hotmagic hotfav].each do |id|
      it "scrolls to the last one with the wheel: #{id}" do
        vars.each { |v| suite.instance_variable_set(v, nil) }
        hidden = suite::L6_IDS.to_h { |p| [p, [0, 0, 200, 150, false]] }
        suite.instance_variable_set(:@settings, suite::DEFAULT_SETTINGS.merge('design' => 'l6', 'l6' => hidden.merge(id => [0, 0, 200, 100, true])))
        events = Queue.new
        shown, bindings = page(id, events)
        expect(shown).not_to include('hot_s_29')
        _, turn = bindings.find { |(cid, event), _| cid.end_with?("l6w_#{id}") && event.to_s == 'scroll' }
        40.times { turn.call(double(payload: { delta_y: 100, x: 5, y: 5 })) }
        suite.list_scroll(*events.pop.drop(1)) until events.empty?
        shown, = page(id)
        expect(shown).to include('hot_s_29')
      end
    end
  end

  describe 'modules attached as tabs' do
    let(:said) { [] }
    let(:places) { { 'story' => [0, 100, 600, 400, true], 'cs_u0000a' => [700, 0, 200, 150, true], 'cs_u0000b' => [700, 200, 200, 150, true], 'doll' => [950, 0, 94, 182, true], 'prompt' => [0, 520, 600, 24, true] } }
    let(:vars) { %i[@settings @tab_drag @tab_menu @tab_seen @l6_arrange @l6_drag @l6_motion @story_serial @l6_geometry @style_procs] }

    around do |example|
      saved = vars.to_h { |v| [v, suite.instance_variable_get(v)] }
      example.run
    ensure
      saved.each { |v, val| suite.instance_variable_set(v, val) }
    end

    before do
      vars.each { |v| suite.instance_variable_set(v, nil) }
      hidden = suite::L6_IDS.to_h { |id| [id, [0, 0, 200, 150, false]] }
      suite.instance_variable_set(:@settings, suite::DEFAULT_SETTINGS.merge('design' => 'l6', 'l6' => hidden.merge(places),
                                                                            'windows' => [{ 'id' => 'cs_u0000a', 'name' => 'Alpha', 'rules' => [] }, { 'id' => 'cs_u0000b', 'name' => 'Beta', 'rules' => [] }]))
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg) { |text| said << text }
    end

    def view = suite.l6_view
    def ids = suite.tab_groups.map { |g| g[:ids] }

    def page(events = Queue.new, **more)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
      suite.render(tb, { window: [1500, 900] }.merge(spec.busy_model(l6: view, styles: suite.style_view, story_native: true, story: {}, **more)), spec.art, events)
      tb.build.each.to_a
    end

    def keys(tree) = tree.map { |c| c.cid.to_s[%r{[^:/]+\z}] }

    it 'puts one part behind the other in its place, the open one staying open' do
      suite.tab_attach('cs_u0000a', 'story')
      expect(view[:rects].keys).to match_array(%w[story cs_u0000b doll prompt])
      expect(view[:rects]['story']).to eq([0, 116, 600, 384])
      expect(view[:tabs]).to match([include(ids: %w[story cs_u0000a], on: 'story', host: 'story', rect: [0, 100, 600, 400], h: 16)])
      suite.tab_select('cs_u0000a')
      expect(view[:rects]['cs_u0000a']).to eq([0, 116, 600, 384])
      expect(view[:rects]).not_to have_key('story')
      expect(said.last).to include('Alpha is a tab on Story')
    end

    it 'stays inside a place of the smallest size, whatever is open in it' do
      least = suite::L6_MIN[1]
      suite.settings['l6']['cs_u0000b'] = [700, 200, 200, least, true]
      suite.tab_attach('doll', 'cs_u0000b')
      suite.tab_attach('cs_u0000a', 'cs_u0000b')
      %w[cs_u0000b cs_u0000a doll].each do |id|
        suite.tab_select(id)
        _, y, _, h = view[:rects][id]
        expect([y, h]).to eq([200 + suite::TAB_H, least - suite::TAB_H]), id
        expect { page }.not_to raise_error
      end
      drawn = page.find { |c| c.cid.to_s.end_with?('l6p_doll') }
      expect(drawn.props[:height] * drawn.props[:scale]).to be <= least
    end

    it 'keeps the group\'s place when its first module goes to another' do
      %w[doll cs_u0000b].each { |id| suite.tab_attach(id, 'story') }
      suite.tab_attach('story', 'cs_u0000a')
      left = view[:tabs].find { |g| g[:ids].include?('cs_u0000b') }
      expect(left).to include(ids: %w[doll cs_u0000b], host: 'cs_u0000b', rect: [0, 100, 600, 400])
    end

    it 'draws a stream of your own in the lowest tab, with the painted story' do
      (28..34).each do |h|
        suite.settings['l6']['cs_u0000b'] = [700, 200, 200, h, true]
        suite.settings['l6'].delete('tabs')
        suite.tab_attach('cs_u0000a', 'cs_u0000b')
        suite.tab_select('cs_u0000a')
        expect { page(story_native: false) }.not_to raise_error, "#{h} pixels"
      end
    end

    it 'separates each again: the attached one back where it was, the host where the group is' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.l6_save('story', [40, 100, 500, 300])
      suite.tab_out('cs_u0000a')
      expect(view).to include(tabs: [])
      expect(view[:rects]).to include('cs_u0000a' => [700, 0, 200, 150], 'story' => [40, 100, 500, 300])
      suite.tab_attach('cs_u0000a', 'story')
      suite.tab_attach('cs_u0000b', 'cs_u0000a')
      expect(ids).to eq([%w[story cs_u0000a cs_u0000b]])
      suite.tab_out('story')
      expect(ids).to eq([%w[cs_u0000a cs_u0000b]])
      expect(view[:rects]).to include('story' => [40, 100, 500, 300], 'cs_u0000a' => [700, 16, 200, 134])
    end

    it 'moves a part from one group to another, the rest staying where they are' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.tab_attach('cs_u0000b', 'story')
      suite.tab_attach('story', 'doll')
      expect(ids).to contain_exactly(%w[cs_u0000a cs_u0000b], %w[doll story])
      expect(view[:tabs].find { |g| g[:ids].include?('cs_u0000a') }[:rect]).to eq([0, 100, 600, 400])
    end

    it 'takes only parts that are shown, never the command line, and nothing to itself' do
      [%w[cs_u0000a prompt], %w[prompt story], %w[cs_u0000a cs_u0000a], %w[cs_u0000a map], %w[map story], %w[cs_u0000a nope]].each { |a, b| suite.tab_attach(a, b) }
      expect(ids).to eq([])
      suite.tab_menu_open('cs_u0000a')
      expect(view[:attach]).to include(name: 'Alpha', list: [%w[story Story], %w[cs_u0000b Beta], %w[doll Doll]])
    end

    it 'is no tab once hidden, and comes back separate' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.part_hide('cs_u0000a')
      expect(ids).to eq([])
      suite.l6_save('cs_u0000a', on: true)
      expect(ids).to eq([])
      expect(view[:rects]['cs_u0000a']).to eq([700, 0, 200, 150])
    end

    it 'opens the part the others are attached to when the open one leaves' do
      %w[cs_u0000a cs_u0000b].each { |id| suite.tab_attach(id, 'story') }
      suite.tabs_save([suite.tab_groups[0].merge(ids: %w[cs_u0000b story cs_u0000a], on: 'cs_u0000a')])
      suite.tab_out('cs_u0000a')
      expect(suite.tab_groups).to eq([{ ids: %w[cs_u0000b story], host: 'story', on: 'story' }])
    end

    it 'marks a tab with lines that came while it was behind, until it is opened' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.story_serial['cs_u0000a'] = 5
      expect(view[:tabs][0][:news]).to eq([])
      suite.story_serial['cs_u0000a'] = 6
      suite.story_serial['story'] = 9
      expect(view[:tabs][0][:news]).to eq(%w[cs_u0000a])
      suite.tab_select('cs_u0000a')
      expect(view[:tabs][0][:news]).to eq([])
    end

    it 'opens a tab with a click and moves it with a drag' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.tab_attach('cs_u0000b', 'story')
      press = ->(id, x, button = 1) { suite.l6_handle([:l6, :press, id, :tab, x, 5, 1.0, button]) }
      press.('cs_u0000b', 100)
      expect(suite.l6_handle([:l6, :release, 102, 5])).to eq(:saved)
      expect(view[:tabs][0]).to include(on: 'cs_u0000b', ids: %w[story cs_u0000a cs_u0000b])
      press.('cs_u0000b', 100)
      suite.l6_motion(Queue.new, -200, 5)
      expect(suite.l6_handle(%i[l6 motion])).to eq(:view)
      expect(view[:tabs][0]).to include(ids: %w[cs_u0000b story cs_u0000a], drag: { id: 'cs_u0000b', x: -300 })
      expect(ids).to eq([%w[story cs_u0000a cs_u0000b]])
      expect { page }.not_to raise_error
      expect(suite.l6_handle([:l6, :release, -200, 5])).to eq(:saved)
      expect(ids).to eq([%w[cs_u0000b story cs_u0000a]])
      expect(press.('story', 100, 3)).to be_nil
      expect(suite.instance_variable_get(:@tab_drag)).to be_nil
    end

    it 'draws the strip, the open part under it without a title, and the menus' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.tab_select('cs_u0000a')
      suite.tab_menu_open('cs_u0000a')
      seen = keys(page)
      expect(seen).to include('l6t_story', 'l6t_cs_u0000a', 'l6tm_story', 'l6n_cs_u0000a', 'to_cs_u0000b')
      expect(seen).not_to include('l6n_story', 'l6p_cs_u0000a', 'to_story')
      suite.tab_out('cs_u0000a')
      expect(keys(page)).not_to include('l6t_story')
    end

    it 'draws any part as a tab, at every text size and in a small place' do
      suite.settings['l6'].transform_values! { |x, y, w, h, _| [x, y, w, h, true] }
      suite.settings['l6']['story'] = [0, 0, 60, 30, true]
      all = suite.l6_ids - %w[prompt story]
      all.each { |id| suite.tab_attach(id, 'story') }
      expect(ids[0].size).to eq(all.size + 1)
      [1.0, 3.0].each do |font|
        suite.settings['font-scale'] = font
        (all + ['story']).each do |id|
          suite.tab_select(id)
          expect { page(font: font) }.not_to raise_error
        end
      end
    end

    it 'is one frame for the group while arranging, named for all of it' do
      suite.tab_attach('cs_u0000a', 'story')
      suite.tab_select('cs_u0000a')
      suite.instance_variable_set(:@l6_arrange, true)
      expect(view[:rects]).to include('story' => [0, 100, 600, 400])
      expect(view[:rects]).not_to have_key('cs_u0000a')
      words = page.flat_map { |c| Array(c.props[:layers]).filter_map { |l| l[:text] } }
      expect(words).to include('STORY + ALPHA')
    end

    it 'keeps the groups in a copy of the layout and through a file, and leaves out what is not one' do
      suite.tab_attach('cs_u0000a', 'story')
      group = { 'ids' => %w[story cs_u0000a], 'host' => 'story', 'on' => 'story' }
      expect(suite.layout_copy('l6')['tabs']).to eq([group])
      expect(suite.transfer_value('l6', suite.settings['l6'])['tabs']).to eq([group])
      odd = [group, group, 3, { 'ids' => 'x' }, { 'ids' => ['doll'] }, { 'ids' => ['doll', 7, 'map'], 'host' => 'zz' }]
      expect(suite.transfer_value('l6', { 'tabs' => odd })).to eq('tabs' => [group, { 'ids' => %w[doll map], 'host' => 'doll', 'on' => 'doll' }])
      expect(suite.transfer_value('l6', { 'tabs' => 'x' })).to eq({})
    end
  end

  describe 'the pictures LODE comes with' do
    let(:dir) { Dir.mktmpdir('lode-gray') }
    let(:pictures) { Lode::Pictures }
    let(:src) { { prefix: '/data/', pics: '/pics/' } }

    after do
      FileUtils.rm_rf(dir)
      suite.apply_icon_sizes(spec.busy_model)
    end

    def picture(ink, drawn: '901.magic', dim: false)
      suite.apply_icon_sizes(icons: 'icons', icon_color: ink)
      layers = []
      suite.hot_draw(layers, src, 'hotmagic', { key: 'k', top: '901', kind: :attack, drawn: drawn, dim: dim }, 0, 0, 60)
      layers.find { |l| l[:kind] == :image }
    end

    it 'has one for every spell, move, status and feed, all as palette PNGs' do
      expect(suite::Line::USES.keys.reject { |id| suite::HotArt.have?(suite::Line.name_of(id)) }).to be_empty
      expect((suite::HOT_SPELL_DRAWN.values + suite::HOT_STANCE_DRAWN.values).reject { |d| suite::HotArt.have?(d.split('.').first) }).to be_empty
      expect(pictures.names('status').keys).to include('other_buff', 'other_debuff', *suite::RT_ART.values)
      expect(pictures.names('feed').keys).to match_array(Lode::Traced::MSG.keys)
      suite::DOLLS.each_value { |d| expect(File.file?(File.join(pictures::DIR, d[:file]))).to be(true) if d[:pics] }
      Dir.glob(File.join(pictures::DIR, 'hotbar', '*.png')).each do |path|
        expect(pictures.chunks(File.binread(path)).map(&:first)).to eq(%w[IHDR PLTE tRNS IDAT IEND]), path
      end
    end

    it 'gives each armor skill a picture of its own' do
      art = suite::LichArt
      names = art::ARMOR.map do |num, (name, pic)|
        expect([art.effect(name), art::SPELLS[num]]).to eq([pic, pic])
        expect(suite::StatusArt.pick('shield.armor', slug: art.effect(name), name: name)).to eq(pic)
        pic
      end
      expect(names.uniq.size).to eq(7)
    end

    it 'makes the grayscale ones by changing only the palette, dark to light' do
      png = File.binread(File.join(pictures::DIR, 'hotbar', '901.png'))
      was = pictures.chunks(png).to_h
      now = pictures.chunks(pictures.gray_png(png)).to_h
      grays = now['PLTE'].bytes.each_slice(3).to_a
      expect(grays.all? { |rgb| rgb.uniq.size == 1 }).to be(true)
      expect(grays.map(&:first).minmax).to eq([0, 255])
      expect(now.except('PLTE')).to eq(was.except('PLTE'))
      light = was['PLTE'].bytes.each_slice(3).map { |r, g, b| (r * 0.35) + (g * 0.5) + (b * 0.15) }
      order = light.each_index.sort_by { |i| light[i] }.map { |i| grays[i].first }
      expect(order).to eq(order.sort)
    end

    it 'makes the statuses white, as solid as they are light, and the bars as light as they were' do
      read = ->(png) { pictures.chunks(png).to_h.then { |c| [c['PLTE'].bytes.each_slice(3).to_a, c['tRNS'].to_s.bytes, c['IDAT']] } }
      dot = lambda do |rgbs| # a picture of one row, a pixel of each color
        head = [rgbs.size, 1, 8, 3, 0, 0, 0].pack('NNC5')
        "\x89PNG\r\n\x1A\n".b + [['IHDR', head], ['PLTE', rgbs.flatten.pack('C*')], ['IDAT', Zlib::Deflate.deflate([0, *rgbs.each_index].pack('C*'))], ['IEND', '']]
          .map { |type, data| pictures.chunk(type, data) }.join
      end
      colors, clear, = read.(pictures.white_png(dot.([[0, 0, 0], [90, 90, 90], [250, 250, 250], [220, 20, 20]])))
      expect(colors.uniq).to eq([[255, 255, 255]])
      expect(clear.values_at(0, 2)).to eq([0, 255])
      expect(clear[1]).to be_between(158, 200)
      expect(clear[3]).to be > 180 # a strong red is not a dark
      colors, clear, = read.(pictures.plain_gray_png(dot.([[0, 0, 0], [100, 100, 100], [255, 255, 255]])))
      expect(colors).to eq([[0] * 3, [107] * 3, [255] * 3])
      expect(clear).to be_empty
      stun = File.binread(File.join(pictures::DIR, 'status', 'stun.png'))
      expect(read.(pictures.white_png(stun)).last).to eq(read.(stun).last) # the same drawing
    end

    it 'can make every one: 8 bits, a palette, no interlace, no row filters' do
      expect(Dir.children(pictures::DIR)).to match_array(%w[bars dolls feed hazards hotbar looks status]) # no grayscale copies
      Dir.glob(File.join(pictures::DIR, "{#{pictures::GRAYS.keys.join(',')}}", '*.png')).each do |path|
        parts = pictures.chunks(File.binread(path)).to_h
        width, height, depth, type, _, _, lace = parts['IHDR'].unpack('NNC5')
        expect([depth, type, lace]).to eq([8, 3, 0]), path
        rows = Zlib::Inflate.inflate(parts['IDAT'])
        expect(rows.bytesize).to eq(height * (width + 1)), path
        expect((0...height).map { |y| rows.getbyte(y * (width + 1)) }.uniq).to eq([0]), path
      end
    end

    it 'makes none, rather than a wrong one, of a picture saved another way' do
      png = File.binread(File.join(pictures::DIR, 'hotbar', '901.png'))
      parts = pictures.chunks(png)
      again = ->(**new) { png.byteslice(0, 8) + parts.map { |type, data| pictures.chunk(type, new[type.to_sym] || data) }.join }
      head = parts.assoc('IHDR').last
      width, height = head.unpack('NN')
      rows = Zlib::Inflate.inflate(parts.assoc('IDAT').last)
      filtered = (0...height).map do |y|
        row = rows.byteslice(y * (width + 1) + 1, width).bytes
        [1, *row.each_with_index.map { |b, x| (b - (x.zero? ? 0 : row[x - 1])) & 255 }].pack('C*')
      end.join
      expect(pictures.gray_png(again.call)).not_to be_nil
      expect(pictures.gray_png(again.call(IDAT: Zlib::Deflate.deflate(filtered)))).to be_nil
      [[8, 4], [9, 2], [12, 1]].each do |at, value| # depth, colour type, interlace
        bad = head.dup
        bad.setbyte(at, value)
        expect(pictures.gray_png(again.call(IHDR: bad))).to be_nil
      end
    end

    it 'makes them once, and again only the ones that changed or are gone' do
      allow(pictures).to receive(:names).and_call_original
      allow(pictures).to receive(:names).with('hotbar').and_return({ '901' => true, '902' => true, '903' => true })
      %w[status bars hazards].each { |kind| allow(pictures).to receive(:names).with(kind).and_return({}) }
      gray = File.join(dir, pictures::GRAY)
      expect(pictures.ensure_gray(dir)).to eq(3)
      expect(pictures.ensure_gray(dir)).to eq(0)
      File.delete(File.join(gray, '902.png'))
      list = File.join(gray, pictures::GRAY_LIST)
      File.write(list, File.read(list).sub(/^903 \h+/, '903 0'))
      expect(pictures.ensure_gray(dir)).to eq(2)
      File.write(list, "901\n\n") # cut short
      expect(pictures.ensure_gray(dir)).to eq(3)
      expect(Dir.children(gray)).to contain_exactly('901.png', '902.png', '903.png', 'made.txt')
      allow(pictures).to receive(:names).with('status').and_return({ 'stun' => true })
      allow(pictures).to receive(:names).with('bars').and_return({ 'rim' => true })
      expect(pictures.ensure_gray(dir)).to eq(2)
      expect(%w[gray_status1/stun.png gray_bars1/rim.png].map { |f| File.file?(File.join(dir, f)) }).to all(be(true))
      white, gray = %w[gray_status1/stun.png gray_bars1/rim.png].map { |f| pictures.chunks(File.binread(File.join(dir, f))).to_h['PLTE'].bytes.uniq }
      expect([white == [255], gray.size > 10]).to eq([true, true]) # each in its own way
    end

    it 'shows one in color when its grayscale could not be made, and still makes the others' do
      allow(pictures).to receive(:names).and_call_original
      { 'hotbar' => %w[gone 901], 'status' => %w[stun sleep], 'bars' => [], 'hazards' => [] }.each do |kind, list|
        allow(pictures).to receive(:names).with(kind).and_return(list.to_h { |n| [n, true] })
      end
      allow(suite::Art).to receive(:place).and_wrap_original { |real, path, data| path.end_with?('stun.png') ? raise(Errno::EACCES) : real.call(path, data) }
      expect(pictures.ensure_gray(dir)).to eq(2)
      expect(pictures.url(src, 'hotbar', 'gone', gray: true)).to eq('/pics/hotbar/gone.png')
      expect(pictures.url(src, 'hotbar', '901', gray: true)).to eq('/data/gray1/901.png')
      allow(suite).to receive(:mono?).and_return(true)
      expect(suite::StatusArt.image(src, 'stun')).to eq(src: '/pics/status/stun.png')
      expect(suite::StatusArt.image(src, 'sleep')).to include(src: '/data/gray_status1/sleep.png', tint: suite::MONO_INK)
      allow(suite::Art).to receive(:place).and_call_original
      expect(pictures.ensure_gray(dir)).to eq(1) # the next start
      expect(pictures.url(src, 'status', 'stun', gray: true)).to eq('/data/gray_status1/stun.png')
    ensure
      pictures.instance_variable_get(:@unmade).clear
    end

    describe 'a damaged file' do
      let(:few) { { 'hotbar' => %w[901 902 903], 'status' => %w[stun sleep], 'bars' => %w[rim], 'hazards' => %w[hazard_acid_mist] } }

      before do
        allow(pictures).to receive(:names).and_call_original
        few.each { |kind, list| allow(pictures).to receive(:names).with(kind).and_return(list.to_h { |n| [n, true] }) }
        pictures.instance_variable_get(:@unmade).clear
      end

      after { pictures.instance_variable_get(:@unmade).clear }

      # Those a page shows in color; each of the others has its grayscale file.
      def colored
        few.flat_map { |kind, list| list.map { |name| [kind, name, pictures.url(src, kind, name, gray: true)] } }.filter_map do |kind, name, url|
          next name if url == "/pics/#{kind}/#{name}.png"

          expect(File.file?(url.sub('/data', dir))).to be(true), "#{url} is named on the page and is not there"
        end.grep(String)
      end

      it 'stops at its own picture when that is cut off, at every start' do
        cut = File.join(pictures::DIR, 'hotbar', '901.png')
        whole = File.binread(cut)
        allow(File).to receive(:binread).and_call_original
        allow(File).to receive(:binread).with(cut).and_return(whole.byteslice(0, 9)) # inside a length: a TypeError, in Lich too
        expect { pictures.chunks(File.binread(cut)) }.to raise_error(TypeError)
        2.times do
          safe = suite.safely('grayscale pictures', nil) { pictures.ensure_gray(dir) }
          expect([safe.nil?, colored]).to eq([false, %w[901]])
        end
        allow(File).to receive(:binread).with(cut).and_return(whole)
        expect([pictures.ensure_gray(dir), colored]).to eq([1, []]) # once it is whole again
      end

      it 'stops at one a converter fails on, whatever the error' do
        allow(pictures).to receive(:white_png).and_wrap_original { |real, png| png == File.binread(File.join(pictures::DIR, 'status', 'stun.png')) ? raise(NoMethodError, 'odd') : real.call(png) }
        expect([pictures.ensure_gray(dir), colored]).to eq([6, %w[stun]])
      end

      it 'makes them all again when their list is not text, or cannot be read' do
        pictures.ensure_gray(dir)
        list = File.join(dir, pictures::GRAY, pictures::GRAY_LIST)
        File.binwrite(list, "\xFF\xFE\x00 \xC3\n")
        expect([suite.safely('grayscale pictures', nil) { pictures.ensure_gray(dir) }, colored]).to eq([3, []])
        %i[read binread].each { |how| allow(File).to receive(how).and_wrap_original { |real, path, *more| path == list ? raise(Errno::EACCES) : real.call(path, *more) } }
        expect([suite.safely('grayscale pictures', nil) { pictures.ensure_gray(dir) }, colored]).to eq([3, []])
      end

      it 'leaves every folder in color when the work ends early' do
        allow(pictures).to receive(:make_grays).and_raise(IOError)
        suite.safely('grayscale pictures', nil) { pictures.ensure_gray(dir) }
        expect(colored).to match_array(few.values.flatten)
      end
    end

    it 'draws a hotbar button in full color or grayscale, never tinted, and dims it when not ready' do
      expect(picture('full')).to include(src: '/pics/hotbar/901.png')
      expect(picture('bw')).to include(src: '/data/gray1/901.png')
      expect([picture('full'), picture('bw')].any? { |l| l.key?(:tint) }).to be(false)
      expect(picture('bw', dim: true)).to include(src: '/data/gray1/901.png', opacity: 0.38)
      expect(picture('bw', drawn: 'keys.stun')).to include(src: "/data/#{suite::Line.file_name('keys')}", tint: anything)
    end

    it 'draws a status in full color, or white in grayscale' do
      { false => { src: '/pics/status/stun.png' }, true => { src: '/data/gray_status1/stun.png', tint: suite::MONO_INK } }.each do |mono, want|
        layers = []
        suite.in_window('buffs', mono: mono) { suite.icon(layers, src, 'bolt.stun', 0, 0, 24) }
        expect(layers.first).to include(want)
        expect(layers.first.key?(:tint)).to be(mono)
      end
    end

    it 'takes the looks saved before for the nearest one now' do
      expect(%w[line icons art lich emoji text].map { |v| suite.status_mode(v) }).to eq(%w[icons icons icons icons icons text])
      expect(%w[color full bw grayscale gray].map { |v| suite.status_ink(v) }).to eq(%w[full full bw bw bw])
      expect(suite.status_ink('pink')).to be_nil
      sizes = suite.status_windows(icons: 'line', icon_color: 'color', styles: { 'buffs' => { 'status' => 'line', 'ink' => 'color' }, 'hotbar' => { 'ink' => 'bw' } })
      expect(sizes['buffs']).to include(mode: 'icons', mono: false)
      expect(sizes['hotbar']).to include(mode: 'icons', mono: true)
      expect([suite.next_status_mode('text'), suite.next_status_mode('icons'), suite.next_status_ink('full'), suite.next_status_ink('bw')]).to eq(%w[icons text bw full])
    end
  end

  describe 'the traced art' do
    let(:dir) { Dir.mktmpdir('lode-traced') }
    let(:traced) { Lode::Traced }

    after { FileUtils.rm_rf(dir) }

    def png_size(path) = File.binread(path)[16, 8].unpack('NN')

    it 'draws every feed picture at the width the feeds show it' do
      traced.ensure_msg(dir)
      traced::MSG.each_key do |name|
        w, h = png_size(File.join(dir, 'msg1', 'line', "#{name}.png"))
        expect(h).to eq(96)
        expect(w).to be_within(1).of(suite.msg_w(name, 96)), name
      end
    end

    it 'draws the Help picture again over an older one, and only it, once' do
      traced.ensure_msg(dir)
      line = File.join(dir, 'msg1', 'line')
      expect(png_size(File.join(line, 'help.png'))).to eq([104, 96])
      # As an install from before drawn.txt: the lantern still there.
      File.delete(File.join(line, 'drawn.txt'))
      File.binwrite(File.join(line, 'help.png'), File.binread(File.join(line, 'general.png')))
      before = File.mtime(File.join(line, 'general.png'))
      sleep 0.05
      traced.ensure_msg(dir)
      expect(png_size(File.join(line, 'help.png'))).to eq([104, 96])
      expect(File.mtime(File.join(line, 'general.png'))).to eq(before)
      again = File.mtime(File.join(line, 'help.png'))
      traced.ensure_msg(dir)
      expect(File.mtime(File.join(line, 'help.png'))).to eq(again)
      # A drawn.txt cut short: missing pictures are drawn again, and it is whole after.
      File.write(File.join(line, 'drawn.txt'), "general\nhel")
      File.delete(File.join(line, 'help.png'))
      expect { traced.ensure_msg(dir) }.not_to raise_error
      expect(File.file?(File.join(line, 'help.png'))).to be(true)
      expect(File.read(File.join(line, 'drawn.txt')).lines.size).to eq(traced::MSG.size)
      expect(Dir.children(line).grep(/\.tmp\z/)).to be_empty
      # With nothing to draw, the next start leaves it as it is.
      allow(File).to receive(:write).and_call_original
      traced.ensure_msg(dir)
      expect(File).not_to have_received(:write)
    end

    it 'says what each chat picture means when the mouse is over it' do
      allow(suite).to receive_messages(text_mode?: false, mono?: false)
      src = { prefix: '/p/', pics: '/pics/', msg: true }
      feed = { lines: ['[Help] Quinn thinks, "How do I skin?"', '[Guild] Mara thinks, "Hello."', 'Arlen [RIP] Landing'], back: 0, total: 3 }
      l = []
      suite.feed_layers(l, src, 0, 600, 200, 'THOUGHTS', feed, 'none', :thoughts)
      tips = l.select { |x| x[:kind] == :region && x[:key].start_with?('feed_pic_') }
      expect(tips.map { |x| x[:label] }).to eq([suite::MSG_TIPS['help'], 'Guild: an ESP channel (ESP TUNE Guild to follow it)', suite::MSG_TIPS['death']])
      expect(tips.map { |x| x[:key] }.uniq.size).to eq(3)
      expect(tips.none? { |x| x[:activates] }).to be(true)
      # Narrow, the message wraps before its ] : the tip still names the channel.
      [60, 160].each do |w|
        l = []
        suite.feed_layers(l, src, 0, w, 400, 'THOUGHTS', { lines: ['[Guild] Mara thinks, "Hello."'], back: 0, total: 1 }, 'none', :thoughts)
        tip = l.find { |x| x[:kind] == :region && x[:key].start_with?('feed_pic_') }
        expect(tip[:label]).to eq('Guild: an ESP channel (ESP TUNE Guild to follow it)'), w.to_s
      end
      expect(suite::MSG_TIPS.keys.sort).to eq((suite::MSG_CHANNELS.values + %w[announcement death thoughts]).uniq.sort)
    end

    it 'shows the feed pictures in full color, or the white ones in grayscale' do
      src = { prefix: '/p/', pics: '/pics/', msg: true }
      allow(suite).to receive(:mono?).and_return(false)
      expect(suite.msg_image(src, 'help', 0, 0, 16)).to include(src: '/pics/feed/help.png')
      expect(suite.msg_image(src, 'help', 0, 0, 16)).not_to have_key(:tint)
      allow(suite).to receive(:mono?).and_return(true)
      expect(suite.msg_image(src, 'help', 0, 0, 16)).to include(src: '/p/msg1/line/help.png', tint: suite::MONO_INK)
    end
  end

  describe 'speech, thoughts and announcements coloured as the story is' do
    let(:store) { { 'saga' => {} } }

    before do
      allow(suite).to receive(:settings).and_return(store)
      allow(suite).to receive(:alert_feed)
      allow(suite).to receive(:story_push)
      %i[@feed @feed_src @feed_at @feed_back @story_rules @hl_preview @dialog @feed_paint].each { |v| suite.instance_variable_set(v, nil) }
    end

    after { %i[@feed @feed_src @feed_at @feed_back @story_rules @hl_preview @dialog @feed_paint].each { |v| suite.instance_variable_set(v, nil) } }

    def feed_texts(kind)
      l = []
      suite.feed_layers(l, {}, 0, 600, 200, 'FEED', suite.feed_state[kind], 'none', kind)
      l.select { |x| x[:kind] == :label && x[:y] >= suite.title_px }
    end

    it 'draws a line in its preset colour, and a highlight added later recolours it' do
      suite.feed_add(:speech, nil, [['Mallory says, ', 'speech'], ['"Hello there."', nil]])
      speech = suite.story_rgb(suite.story_presets.dig('speech', 'color'))
      expect(feed_texts(:speech).map { |x| [x[:text], x[:foreground]] }).to include(['Mallory says, ', speech])

      store['saga'] = { 'highlights' => [{ 'src' => 'Hello', 'color' => '#ff0000' }] }
      suite.instance_variable_set(:@story_rules, nil)
      red = feed_texts(:speech).find { |x| x[:text] == 'Hello' }
      expect(red && red[:foreground]).to eq(suite.rgb(255, 0, 0))
    end

    it 'colours thoughts and announcements by their highlights too' do
      store['saga'] = { 'highlights' => [{ 'src' => 'Onslaught', 'color' => '#00ff00', 'scope' => 'line' }] }
      suite.feed_add(:thoughts, '[General] Mallory thinks, "Onslaught soon."')
      suite.feed_add(:announcements, 'An Onslaught begins in Icemule.')
      green = suite.rgb(0, 255, 0)
      expect(feed_texts(:thoughts).map { |x| x[:foreground] }.uniq).to eq([green])
      time, *said = feed_texts(:announcements)
      expect(said.map { |x| x[:foreground] }.uniq).to eq([green])
      expect(time[:foreground]).to eq(suite::CAPTION)
    end

    it 'colours a whole name that starts as its channel\'s tag does, the picture in the tag\'s place' do
      store['saga'] = { 'highlights' => [{ 'src' => 'Mara', 'color' => '#ff0000' }] }
      suite.feed_add(:thoughts, '[Merchant] Mara thinks, "Selling."')
      allow(suite).to receive(:text_mode?).and_return(false)
      l = []
      suite.feed_layers(l, { prefix: '/p/', pics: '/pics/', msg: true }, 0, 600, 200, 'FEED', suite.feed_state[:thoughts], 'none', :thoughts)
      red = l.select { |x| x[:kind] == :label && x[:foreground] == suite.rgb(255, 0, 0) }.map { |x| x[:text] }
      expect(red).to eq(['Mara'])
      # With the tag left in (no pictures), as before.
      expect(feed_texts(:thoughts).select { |x| x[:foreground] == suite.rgb(255, 0, 0) }.map { |x| x[:text] }).to eq(['Mara'])
    end

    describe 'the time in ANNOUNCEMENTS' do
      before { suite.instance_variable_set(:@feed_at, nil) }
      after { suite.instance_variable_set(:@feed_at, nil) }

      def draw(w, src = {})
        l = []
        suite.feed_layers(l, src, 0, w, 200, 'FEED', suite.feed_state[:announcements], 'none', :announcements)
        l
      end

      def say(at, text)
        allow(Time).to receive(:now).and_return(at)
        suite.feed_add(:announcements, text)
        allow(Time).to receive(:now).and_call_original
      end

      it 'stays with its line when the oldest are dropped' do
        stub_const("#{suite}::FEED_KEEP", 3)
        5.times { |i| say(Time.at(1000 + i), "Notice #{i}") }
        expect(suite.feed_lines[:announcements]).to eq(['Notice 2', 'Notice 3', 'Notice 4'])
        expect(suite.feed_state[:announcements][:times]).to eq([1002, 1003, 1004])
      end

      it 'stays with its line when the lines kept from before have none' do
        suite.feed_lines[:announcements].push('old 1', 'old 2', 'old 3')
        suite.feed_sources[:announcements].push([['old 1', nil]], [['old 2', nil]], [['old 3', nil]])
        say(Time.at(1000), 'new')
        expect(suite.feed_state[:announcements][:times]).to eq([nil, nil, nil, 1000])
        expect(feed_texts(:announcements).last(2).map { |x| x[:text] }).to eq([Time.at(1000).strftime('%-I:%M %p'), 'new'])
      end

      it 'is before each one, its wrapped text beside it' do
        say(Time.local(2026, 12, 26, 19, 40, 5), "The portal opens at the top of the hour. #{'More words here. ' * 8}")
        say(Time.local(2026, 12, 27, 0, 5), 'Closing soon.')
        got = feed_texts(:announcements)
        expect(got.first[:text]).to eq('7:40 PM')
        expect(got[-2, 2].map { |x| x[:text] }).to eq(['12:05 AM', 'Closing soon.'])
        words = got.reject { |x| x[:text].match?(/\A\d+:\d\d [AP]M\z/) }
        expect(words.size).to be > 2
        expect(words.map { |x| x[:x] }.uniq.size).to eq(1)
        expect(words.first[:x]).to be > got.first[:x] + suite.text_w('12:05 AM', suite::BODY_SIZE)
      end

      it 'has a row of its own where the part is narrow, after the picture' do
        allow(suite).to receive(:text_mode?).and_return(false)
        say(Time.local(2026, 12, 26, 19, 40), '[Announcement] The portal opens soon.')
        l = draw(150, { prefix: '/p/', pics: '/pics/', msg: true })
        time = l.find { |x| x[:text] == '7:40 PM' }
        pics = l.select { |x| x[:kind] == :image }
        words = l.select { |x| x[:kind] == :label && x[:y] > time[:y] }
        expect(pics.map { |x| x[:y] }).to eq([time[:y]])
        expect(time[:x]).to be > pics[0][:x] + pics[0][:w]
        expect(words.map { |x| x[:text] }.join(' ')).to eq('The portal opens soon.')
      end

      it 'stays with its line scrolled back, and no other feed has one' do
        60.times { |i| say(Time.local(2026, 12, 26, 1, i), "Notice #{i}") }
        suite.feed_scroll(:announcements, -4)
        state = suite.feed_state[:announcements]
        expect(state[:lines].last).to eq('Notice 47')
        expect(Time.at(state[:times].last).min).to eq(47)
        expect(state[:times].size).to eq(state[:lines].size)
        suite.feed_add(:thoughts, 'Hm.')
        expect(suite.feed_state[:thoughts]).not_to have_key(:times)
      end
    end

    it 'keeps a plain line plain: one label in the feed colour' do
      suite.feed_add(:thoughts, 'Nothing to colour here')
      expect(feed_texts(:thoughts).map { |x| [x[:text], x[:foreground]] }).to eq([['Nothing to colour here', suite::VALUE]])
    end

    it 'shows a highlight being made in the Text Highlights window on the lines already there, and Cancel takes it back' do
      suite.feed_add(:speech, 'Quinn says, "Ready."')
      draft = { 'highlights' => [], 'presets' => suite.story_presets.transform_values(&:dup) }
      suite.instance_variable_set(:@dialog, { kind: 'highlights', draft: draft })
      allow(suite).to receive(:story_repaint).and_call_original
      suite.hl_preview_sync
      expect(suite).not_to have_received(:story_repaint) # opened: nothing to show yet

      draft['highlights'] << { 'src' => 'Ready', 'color' => '#0000ff' }
      suite.hl_preview_sync
      expect(suite).to have_received(:story_repaint).once
      blue = feed_texts(:speech).find { |x| x[:text] == 'Ready' }
      expect(blue && blue[:foreground]).to eq(suite.rgb(0, 0, 255))
      expect(store['saga']['highlights']).to be_nil # nothing saved yet

      suite.dialog_close
      expect(feed_texts(:speech).map { |x| x[:foreground] }.uniq).to eq([suite::VALUE])
      expect(suite).to have_received(:story_repaint).twice
    end
  end

  describe 'creature health as numbers' do
    it 'writes any mix of current, maximum and percent' do
      hp = [150, 300]
      expect(suite.hp_text(hp, [])).to be_nil
      expect(suite.hp_text(hp, %w[current])).to eq('150')
      expect(suite.hp_text(hp, %w[max])).to eq('max 300')
      expect(suite.hp_text(hp, %w[percent])).to eq('50%')
      expect(suite.hp_text(hp, %w[current max])).to eq('150/300')
      expect(suite.hp_text(hp, %w[current max percent])).to eq('150/300 50%')
      expect(suite.hp_text(nil, %w[current])).to be_nil
    end

    it 'draws all three beside the bar on the page, in rows and on the target card, and fits narrow parts' do
      all = %w[current max percent]
      model = spec.busy_model
      model[:suite][:creatures] = model[:suite][:creatures].merge(hp_show: all)
      texts = spec.layers(model).select { |x| x[:kind].to_s == 'label' }.map { |x| x[:text] }
      expect(texts).to include('40/100 40%')
      l = []
      cr = model[:suite][:creatures][:list].first.merge(hp_show: all)
      [400, 160, 90].each do |w|
        l = []
        suite.target_row(l, spec.art, cr, 0, w)
        suite.creature_row(l, spec.art, cr, 60, 20, { col_w: w, hp: true, hp_show: all })
        expect(l.select { |x| x[:w] }.map { |x| x[:w] }.min).to be >= 0, w.to_s
      end
      wide = []
      suite.creature_row(wide, spec.art, cr, 0, 20, { col_w: 400, hp: true, hp_show: all })
      num = wide.find { |x| x[:text] == '40/100 40%' }
      name = wide.find { |x| x[:kind] == :label && x[:text].to_s.include?('troll') }
      expect(num[:x]).to be >= name[:x] + name[:w] # beside the name, not over it
      expect(num[:foreground]).to eq(suite.hp_color(0.4))
    end

    it 'has a switch for each in the CREATURES menu that turns it on and off again' do
      allow(suite).to receive(:save_settings)
      all = suite::CREATURE_HP_SHOWS
      events = Queue.new
      # Click a menu switch through its real callback; returns whether it showed checked.
      click = lambda do |key|
        model = spec.busy_model(l6: suite.l6_view, styles: suite.style_view, dialog: suite.dialog_view)
        model[:suite][:creatures] = model[:suite][:creatures].merge(hp_show: all.select { |k| suite.settings["creature-hp-#{k}"] == true })
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                          root_props: { bare: true, theme: :dark, size: [1500, 900] })
        suite.render(tb, { window: [1500, 900] }.merge(model), spec.art, events)
        btn = tb.build.each.find { |c| c.props[:key] == key }
        tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
        suite.dialog_handle(events.pop(true))
        btn.props[:checked]
      end
      all.each { |k| suite.settings["creature-hp-#{k}"] = false }
      all.each do |k|
        expect(click.call("hp_#{k}")).to be(false)
        expect(suite.settings["creature-hp-#{k}"]).to be(true), k
      end
      all.each do |k| # each one off again, with the others still on
        expect(click.call("hp_#{k}")).to be(true)
        expect(suite.settings["creature-hp-#{k}"]).to be(false), k
      end
    ensure
      all.each { |k| suite.settings.delete("creature-hp-#{k}") }
    end

    it 'gives each TIMERS kind a switch that flips that kind, not the last one listed' do
      kinds = suite::TIMER_KIND_NAMES.map(&:first)
      events = Queue.new
      hidden = [kinds.first]
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                        root_props: { bare: true, theme: :dark, size: [1500, 900] })
      suite.style_menus(tb, events, ['timers'], {}, timers: { hide: hidden })
      tree = tb.build
      binds = tb.instance_variable_get(:@bindings)
      kinds.each do |k|
        btn = tree.each.find { |c| c.props[:key] == "tk_#{k}" }
        expect(btn.props[:checked]).to be(!hidden.include?(k)), k.to_s
        binds.find { |(cid, _), _| cid == btn.cid }.last.call
        expect(events.pop(true)).to eq([:dialog, :timers_show, k, hidden.include?(k)]), k.to_s
      end
    end

    it 'gives each bar of BARS a switch that flips that bar' do
      events = Queue.new
      suite.settings['bar-mana'] = false
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                        root_props: { bare: true, theme: :dark, size: [1500, 900] })
      suite.style_menus(tb, events, %w[bars battle], {})
      tree = tb.build
      binds = tb.instance_variable_get(:@bindings)
      suite::BAR_SHOWS.each_key do |k|
        btns = tree.each.select { |c| c.props[:key] == "gauge_#{k}" }
        expect(btns.size).to eq(1), k
        expect(btns[0].props[:checked]).to be(k != 'mana'), k
        binds.find { |(cid, _), _| cid == btns[0].cid }.last.call
        expect(events.pop(true)).to eq([:dialog, :bar_show, k, k == 'mana']), k
      end
    ensure
      suite.settings['bar-mana'] = true
    end

    it 'puts the health numbers, the target row and the doll back with Reset to default settings' do
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg)
      keys = %w[creature-names target-row creature-brief creature-hp-current creature-hp-max creature-hp-percent doll doll-looks]
      was = keys.to_h { |k| [k, suite.settings[k]] }
      suite.settings.merge!('creature-names' => 'full', 'target-row' => true, 'creature-brief' => false, 'creature-hp-current' => false,
                            'creature-hp-max' => false, 'creature-hp-percent' => false, 'doll' => 'auto', 'doll-looks' => true)
      expect(suite.part_resets & %w[creatures doll]).to eq([])
      suite.settings.merge!('creature-hp-max' => true, 'target-row' => false, 'creature-brief' => true)
      expect(suite.part_resets).to include('creatures') # offered, with only these changed
      suite.part_reset('creatures')
      expect(suite.settings.values_at('creature-hp-max', 'target-row', 'creature-brief')).to eq([false, true, false])
      suite.settings.merge!('doll' => 'male', 'doll-looks' => false)
      expect(suite.part_resets).to include('doll')
      suite.instance_variable_set(:@looks_wanted, nil)
      suite.part_reset('doll')
      expect(suite.settings.values_at('doll', 'doll-looks')).to eq(['auto', true])
      expect(suite.instance_variable_get(:@looks_wanted)).to be(true) # your looks drawn again
    ensure
      was&.each { |k, v| v.nil? ? suite.settings.delete(k) : suite.settings[k] = v }
    end

    it 'resets the switches of AS/CS/DS/TD, and is not offered while they are as they start' do
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg)
      keys = %w[combat-show combat-order combat-head combat-stance combat-short combat-lines]
      was = keys.to_h { |k| [k, suite.settings[k]] }
      # (the table is compared as text and read back as text: a true in it is never equal, and cannot be read)
      expect(suite::PART_SWITCHES.values.flat_map(&:values)).to all(be_a(String))
      suite.settings.merge!('combat-show' => 'both', 'combat-order' => 'together', 'combat-head' => true, 'combat-stance' => true,
                            'combat-short' => false, 'combat-lines' => false)
      expect(suite.part_resets).not_to include('bonuses')
      suite.settings.merge!('combat-head' => false, 'combat-short' => true)
      expect(suite.part_resets).to include('bonuses')
      suite.part_reset('bonuses')
      expect(suite.settings.values_at('combat-head', 'combat-stance', 'combat-short', 'combat-lines')).to eq([true, true, false, false])
    ensure
      was&.each { |k, v| v.nil? ? suite.settings.delete(k) : suite.settings[k] = v }
    end

    it "uses Lich's estimate when the game sends no numbers, as creaturewindow did" do
      kind = Struct.new(:max_hp).new(120)
      rec = Struct.new(:template, :max_hp, :current_hp, :health, :max_health).new(kind, 120, -4, nil, nil)
      allow(suite).to receive(:creature_record).and_return(rec)
      expect(suite.creature_hp('1')).to eq([0, 120])
      rec.health = 30
      rec.max_health = 60
      expect(suite.creature_hp('1')).to eq([30, 60]) # the game's own numbers first
      # Neither: Lich's max_hp guesses 400, which is no health to show.
      rec.template = nil
      rec.max_hp = 400
      rec.current_hp = 400
      rec.health = rec.max_health = nil
      expect(suite.creature_hp('1')).to be_nil
    end
  end

  describe 'the ESP channels of THOUGHTS' do
    let(:store) { { 'saga' => {}, 'design' => 'custom1' } }
    let(:pushed) { [] }
    let(:vars) { %i[@feed @feed_src @feed_at @feed_back @feed_shown @feed_count @feed_paint @story_rules @esp_apart] }

    before do
      allow(suite).to receive(:settings).and_return(store)
      allow(suite).to receive_messages(alert_feed: nil, save_settings: nil)
      allow(suite).to receive(:story_push) { |id, line| pushed << [id, line[1].map(&:first).join] }
      vars.each { |v| suite.instance_variable_set(v, nil) }
    end

    after { vars.each { |v| suite.instance_variable_set(v, nil) } }

    def hear(*lines) = lines.each { |line| suite.feed_add(:thoughts, line) }
    def shown(kind) = suite.feed_state[kind][:lines].map { |x| x.is_a?(Hash) ? x[:text] : x }

    let(:help) { '[Help] Mallory thinks, "Where is the bank?"' }
    let(:sale) { '[Merchant] Mara thinks, "Selling [Help] scrolls."' }
    let(:alone) { 'You hear the faint thoughts of Quinn echo in your mind: "Hi."' }
    let(:other) { '[Cabal] Quinn thinks, "Tonight."' }

    it 'keeps each channel beside the thoughts, and shows them all in THOUGHTS until told otherwise' do
      hear(help, sale, alone, other)
      expect(shown(:thoughts)).to eq([help, sale, alone, other])
      expect([shown(:esphelp), shown(:espmerchant), shown(:espgeneral)]).to eq([[help], [sale], []])
      hear(quoting = 'You hear the faint thoughts of Quinn echo in your mind: "Ask on [Help]."') # (a word in a thought is no channel)
      expect([shown(:thoughts).last, shown(:esphelp)]).to eq([quoting, [help]])
      expect(suite::DEFAULT_SETTINGS.values_at(*suite::ESP_KEYS.values)).to all(be(true))
    end

    it 'leaves a channel out by its switch, and has its lines back in their places when it is on again' do
      hear(help, sale, alone, other)
      suite.esp_set('espmerchant', false)
      expect(shown(:thoughts)).to eq([help, alone, other])
      expect(shown(:espmerchant)).to eq([sale])
      expect(suite.feed_state[:thoughts][:total]).to eq(3)
      hear(sale)
      expect(shown(:thoughts)).to eq([help, alone, other])
      suite.esp_set('espmerchant', true)
      expect(shown(:thoughts)).to eq([help, sale, alone, other, sale])
      suite.esp_set('nosuch', false)
      expect(store.keys.grep(/thoughts-/)).to eq(['thoughts-merchant'])
    end

    it 'leaves a channel to its own module while that shows, on the board, behind a tab or in a module of your own' do
      hear(help, sale)
      expect(suite.esp_view({ rects: { 'esphelp' => [0, 0, 9, 9] } })).to eq(apart: [:esphelp], off: [])
      expect([shown(:thoughts), shown(:esphelp)]).to eq([[sale], [help]])
      suite.esp_view({ rects: { 'cp_u1234' => [0, 0, 9, 9] }, panels: { 'cp_u1234' => { parts: ['espmerchant'] } } })
      expect(shown(:thoughts)).to eq([help])
      # that module behind another tab: still apart
      suite.esp_view({ rects: { 'speech' => [0, 0, 9, 9] }, tabs: [{ ids: %w[speech cp_u1234], on: 'speech' }], panels: { 'cp_u1234' => { parts: ['espmerchant'] } } })
      expect(shown(:thoughts)).to eq([help])
      suite.esp_view({ rects: { 'speech' => [0, 0, 9, 9] }, panels: { 'cp_u1234' => { parts: ['espmerchant'] } } }) # one that is hidden
      expect(shown(:thoughts)).to eq([help, sale])
      suite.esp_view({ rects: {} })
      expect(shown(:thoughts)).to eq([help, sale])
    end

    it 'scrolls by what shows: a channel left out moves nothing, and never scrolls past the end' do
      30.times { |i| hear("[General] Quinn thinks, \"#{i}\"", sale) }
      suite.esp_set('espmerchant', false)
      suite.feed_scroll(:thoughts, -2)
      expect([suite.feed_state[:thoughts][:back], shown(:thoughts).last]).to eq([6, '[General] Quinn thinks, "23"'])
      hear(sale)
      expect(shown(:thoughts).last).to eq('[General] Quinn thinks, "23"')
      hear('[General] Quinn thinks, "30"')
      expect([suite.feed_state[:thoughts][:back], shown(:thoughts).last]).to eq([7, '[General] Quinn thinks, "23"'])
      suite.feed_scroll(:thoughts, -99)
      expect(shown(:thoughts)).to eq(['[General] Quinn thinks, "0"'])
      suite.esp_set('espgeneral', false)
      expect([suite.feed_state[:thoughts][:back], shown(:thoughts)]).to eq([0, []])
      suite.feed_scroll(:esphelp, -1) # one nothing came over yet
      expect(suite.feed_state[:esphelp]).to include(back: 0, total: 0)
    end

    it 'keeps the lines of both to the same bound' do
      stub_const('Lode::FEED_KEEP', 3)
      5.times { |i| hear("[Help] Quinn thinks, \"#{i}\"", sale) }
      suite.esp_set('espmerchant', false)
      expect(shown(:thoughts)).to eq(['[Help] Quinn thinks, "4"'])
      expect(shown(:esphelp)).to eq((2..4).map { |i| "[Help] Quinn thinks, \"#{i}\"" })
    end

    it 'sends a story window the same lines, and reads a line aloud once, from where it shows' do
      hear(help)
      suite.esp_set('esphelp', false)
      hear(help)
      expect(pushed).to eq([['thoughts', help], ['esphelp', help], ['esphelp', help]])
      expect(suite.reader_source?('esphelp', {})).to be(false) # left out, and no module: not read
      suite.esp_view({ rects: { 'esphelp' => [0, 0, 9, 9] } })
      expect([suite.reader_source?('esphelp', {}), suite.reader_source?('esphelp', { 'reader-thoughts' => false })]).to eq([true, false])
    end

    it 'shows a module in a free place, each clear of the others, and where you left it the next time' do
      saved = {}
      allow(suite).to receive(:l6_slot).and_return('l6')
      allow(suite).to receive(:l6_framed).and_return([{ 'story' => [0, 0, 400, 300] }, []])
      allow(suite).to receive(:l6_save) { |id, rect, on:| saved[id] = [rect, on] }
      suite.esp_module('esphelp', true)
      rect, on = saved['esphelp']
      expect(rect[2, 2].zip(suite::ESP_START).map { |got, want| want - got }).to all(be_between(0, 8)) # (sizes keep to the grid)
      expect(on).to be(true)
      expect(rect[0] >= 400 || rect[1] >= 300).to be(true)
      store['l6'] = { 'esphelp' => [500, 5, 100, 100, false] }
      suite.esp_module('esphelp', true)
      expect(saved['esphelp']).to eq([nil, true])
      store['l6'] = { 'esphelp' => [0, 0, 300, 200, false] } # (a place under the story, as a copied or imported layout has it)
      suite.esp_module('esphelp', true)
      expect(saved['esphelp'][0]).to eq(rect)
      allow(suite).to receive(:l6_view).and_return({ rects: { 'cp_u1234' => [0, 0, 9, 9] }, panels: { 'cp_u1234' => { parts: ['esphelp'] } } })
      allow(suite).to receive(:custom_names).and_return({ 'cp_u1234' => 'Talk' })
      said = []
      allow(suite).to receive(:msg) { |t| said << t }
      expect(suite).not_to receive(:part_hide)
      suite.esp_module('esphelp', false) # it shows in a module of your own: nothing is hidden, and it says where it is
      expect(said).to contain_exactly(a_string_matching(/Help is in your module Talk: take it out there/))
      RSpec::Mocks.space.proxy_for(suite).reset
      allow(suite).to receive_messages(l6_view: { rects: { 'esphelp' => [0, 0, 9, 9] } }, settings: store)
      expect(suite).to receive(:part_hide).with('esphelp')
      suite.esp_module('esphelp', false)
      suite.esp_module('story', false) # not a channel
    end

    it 'finds a free place from HIDDEN too, where the one it has lies over another part' do
      store.replace(suite::DEFAULT_SETTINGS.merge('design' => 'l6', 'l6' => suite::L6_IDS.to_h { |id| [id, [0, 0, 200, 150, id == 'map']] }
                                                                                         .merge('map' => [1242, 0, 400, 300, true], 'esphelp' => [1242, 0, 400, 120, false], 'speech' => [0, 0, 200, 150, false])))
      allow(suite).to receive(:save_settings)
      suite.l6_click('l6_show_esphelp')
      x, y, w, h, on = store['l6']['esphelp']
      expect(on).to be(true)
      expect(x >= 1642 || x + w <= 1242 || y >= 300 || y + h <= 0).to be(true)
      suite.l6_click('l6_show_speech') # any other part goes where it was
      expect(store['l6']['speech']).to eq([0, 0, 200, 150, true])
    end

    it 'puts the channels beside each other on the widest board too' do
      store.replace(suite::DEFAULT_SETTINGS.merge('design' => 'w5120x1440'))
      allow(suite).to receive(:save_settings)
      ids = %w[esphelp espgeneral espmerchant]
      ids.each { |id| suite.l6_click("l6_show_#{id}") }
      rects, = suite.l6_layout
      ids.each do |id|
        x, y, w, h = rects[id]
        over = rects.except(id).select { |_, (rx, ry, rw, rh)| rx < x + w && rx + rw > x && ry < y + h && ry + rh > y }
        expect(over.keys).to eq([]), "#{id} over #{over.keys}"
      end
    end

    it 'answers the command with where the channel goes now' do
      said = []
      allow(suite).to receive(:msg) { |line| said << line }
      allow(suite).to receive(:l6_view).and_return({ rects: {} })
      expect(suite.esp_said('esphelp', true)).to eq('THOUGHTS shows Help')
      expect(suite.esp_said('esphelp', false)).to eq('THOUGHTS no longer shows Help')
      allow(suite).to receive(:l6_view).and_return({ rects: { 'esphelp' => [0, 0, 9, 9] } })
      suite.instance_variable_set(:@esp_apart, nil) # (as at the start, before the board was read)
      expect(suite.esp_said('esphelp', true)).to match(/set to show Help, but Help goes to its own module/)
      expect(suite.esp_said('esphelp', false)).to eq('THOUGHTS no longer shows Help')
    end

    it 'has both choices in the right-click menu of THOUGHTS, and no other part has them' do
      store.replace(suite::DEFAULT_SETTINGS.merge('design' => 'l6', 'thoughts-general' => false,
                                                  'l6' => suite::L6_IDS.to_h { |id| [id, [0, 0, 200, 150, %w[thoughts esphelp speech].include?(id)]] }))
      hear(help, sale)
      l6 = suite.l6_view
      esp = suite.esp_view(l6)
      expect(esp).to eq(apart: [:esphelp], off: ['espgeneral'])
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
      feed = { feed: suite.feed_state }
      suite.render(tb, { window: [1500, 900] }.merge(spec.busy_model(l6: l6, esp: esp, styles: suite.style_view, feed_pictures: true).then { |m| m.merge(suite: m[:suite].merge(feed)) }), spec.art, Queue.new)
      tree = tb.build.each.to_a
      boxes = tree.select { |c| c.props[:key].to_s.start_with?('esp_in_', 'esp_mod_') && c.props.key?(:checked) }.to_h { |c| [c.props[:key], c.props.values_at(:label, :checked, :disabled)] }
      expect(boxes.size).to eq(2 * suite::ESP_CHANNELS.size)
      expect(boxes['esp_in_esphelp'][0, 2]).to eq(['Help (in its own module)', false])
      expect(boxes['esp_in_esphelp'][2]).to be(true)
      expect(boxes['esp_in_espgeneral'][1]).to be(false)
      expect(boxes['esp_in_espmerchant'][1]).to be(true)
      expect([boxes['esp_mod_esphelp'][1], boxes['esp_mod_espmerchant'][1]]).to eq([true, false])
      words = ->(id) { tree.find { |c| c.cid.to_s.end_with?("l6p_#{id}") }.props[:layers].filter_map { |y| y[:text] }.join(' ') }
      expect(words.('esphelp')).to include('HELP', 'Where is the bank?')
      expect(words.('thoughts')).to include('THOUGHTS', 'scrolls').and(satisfy { |t| !t.include?('bank') })
      _, flip = tb.bindings.find { |(cid, event), _| cid.to_s.end_with?('esp_in_espmerchant') && event.to_s == 'activate' }
      flip.call(double(payload: {}))
      suite.instance_variable_get(:@style_queue)&.then { |q| suite.dialog_handle(q.pop) until q.empty? }
      expect(store['thoughts-merchant']).to be(false)
    end

    it 'is a module in every list one has to be in, with its own title' do
      suite::ESP_CHANNELS.each do |id, (_, name)|
        expect(suite::L6_NAMES[id]).to eq("Thoughts: #{name}")
        expect([suite::L6_ADDED, suite::L6_FEEDS, suite::SIMPLE_ORDER, suite::L6_PANEL_PARTS, suite::KB_LETTERS.keys, suite::MONO_NEVER]).to all(include(id)), id
        expect(suite.feed_words(id)).to eq([name.upcase, "Nothing heard on #{name} yet"])
        expect(suite.l6_wheel?(id)).to be(true)
      end
      expect(suite.feed_words('thoughts')).to eq(['THOUGHTS', 'No thoughts heard yet'])
      spots = suite::ESP_CHANNELS.keys.map { |id| suite.board_default(suite::BOARD_KEYS.first, id) }
      expect(spots.uniq.size).to eq(spots.size)
    end
  end

  describe 'Settings: in every right-click menu' do
    it 'sends every part, the map and the command line to a SETTINGS tab that exists' do
      names = suite.settings_sections_grouped.map { |sec| sec[:name] }
      suite::L6_PARTS.each do |id, *|
        expect(names).to include(suite.part_settings(id)), id
        expect(suite::PART_SETTINGS).to have_key(id), id
      end
      expect(suite.part_settings('cs_mystream')).to eq('Story')
    end

    it 'puts the entry in each menu on the board, and it opens that tab' do
      tree = spec.build(spec.busy_model(l6: suite.l6_view, styles: suite.style_view, dialog: suite.dialog_view))
      menus = tree.each.select { |c| c.props[:key].to_s.match?(/\Al6cm_[a-z_]+\z/) && c.props[:menu].to_s == 'context' }
      expect(menus.size).to be > 5
      menus.each do |menu|
        id = menu.props[:key].delete_prefix('l6cm_')
        item = menu.children.find { |c| c.props[:key] == 'settings' }
        expect(item&.props&.[](:label)).to eq("Settings: #{suite.part_settings(id)}..."), id
      end
      q = Queue.new
      suite.part_settings_proc(q, 'creatures').call(nil)
      expect(q.pop).to eq([:dialog, :settings_at, 'Creatures'])
    end
  end

  describe 'calendar zones' do
    it 'says so when tzinfo has no zone data, rather than reading the times as UTC unnoticed' do
      engine = LodeCalendarEngine
      engine.instance_variable_set(:@zones, nil)
      engine.instance_variable_set(:@zoneless, nil)
      require 'tzinfo'
      allow(TZInfo::Timezone).to receive(:get).and_raise(TZInfo::DataSourceNotFound)
      expect(engine.zone('America/New_York')).to be_nil
      expect(engine.zoneless?).to be(true)
    ensure
      engine.instance_variable_set(:@zones, nil)
      engine.instance_variable_set(:@zoneless, nil)
    end

    it 'installs the zone gems itself when they are missing, and says times are UTC until then' do
      engine = LodeCalendarEngine
      util = Module.new
      stub_const('Lich::Util', util)
      asked = Queue.new
      util.define_singleton_method(:install_gem_requirements) { |gems| asked << gems }
      suite.instance_variable_set(:@cal_zone_checked, nil)
      suite.instance_variable_set(:@cal_zone_state, nil)
      allow(suite).to receive(:msg)
      allow(engine).to receive(:zone) { engine.instance_variable_set(:@zoneless, true) && nil }
      suite.cal_zones_check!
      expect(asked.pop).to eq({ 'tzinfo' => false, 'tzinfo-data' => false })
      expect(suite.cal_zone_note).to include('install')
      suite.instance_variable_get(:@cal_zone_thread).join
      allow(engine).to receive(:zones_again!) { engine.instance_variable_set(:@zoneless, nil) || true }
      suite.cal_zones_poll!
      expect(suite).to have_received(:msg).with(/time zones installed/)
      expect(suite.cal_zone_note).to be_nil
    ensure
      engine.instance_variable_set(:@zoneless, nil)
      suite.instance_variable_set(:@cal_zone_state, nil)
    end

    it 'keeps saying UTC, and how to fix it, when the install fails' do
      engine = LodeCalendarEngine
      util = Module.new
      stub_const('Lich::Util', util)
      util.define_singleton_method(:install_gem_requirements) { |_| raise 'no network' }
      suite.instance_variable_set(:@cal_zone_checked, nil)
      allow(suite).to receive(:msg)
      allow(engine).to receive(:zone) { engine.instance_variable_set(:@zoneless, true) && nil }
      suite.cal_zones_check!
      suite.instance_variable_get(:@cal_zone_thread).join
      suite.cal_zones_poll!
      expect(suite).to have_received(:msg).with(/no network.*gem install tzinfo tzinfo-data/)
      expect(suite.cal_zone_note).to eq('Times are UTC: the time zone gems are missing.')
    ensure
      engine.instance_variable_set(:@zoneless, nil)
      suite.instance_variable_set(:@cal_zone_state, nil)
    end
  end

  describe 'the timers counted by the browser' do
    let(:fake) do
      m = Module.new
      m.const_set(:CATEGORY_ORDER, [:buffs])
      m.const_set(:CATEGORY_LABELS, { buffs: 'Buffs' })
      { in_pass: ->(&b) { b.call }, invoker_enabled: false, missing_entries: [], missing_position: 'top',
        category_entries: ->(_c) { [['Spirit Warding I', '4:55', 295.3], ['Bravery', '', Float::INFINITY]] },
        category_headers: false, panel_headers: false, spell_lookup: nil, macros: {}, default_action_spell?: false,
        show_bars: true, hide_arrows: true, key: ->(n) { n }, show_bonuses: false, bonus_summary: nil,
        show_totals: false, duration_format: 'native', duration_position: 'right',
        display_text: ->(name, _category = nil) { name } }.each do |name, value|
        value.is_a?(Proc) ? m.define_singleton_method(name, &value) : m.define_singleton_method(name) { |*| value }
      end
      m
    end

    before do
      allow(suite).to receive(:timer_module).and_return(fake)
      allow(suite).to receive(:fx_clock?).and_return(true)
      suite.instance_variable_set(:@timer_ends, nil)
    end

    after do
      suite.instance_variable_set(:@countdown_formats, nil)
      suite.art = nil
    end

    def rows = suite.timers_state[:rows].select { |r| r[:kind] == :row }

    it 'gives two rows with the same command keys of their own, so the page is never refused' do
      spell = Struct.new(:num).new(140)
      fake.define_singleton_method(:category_entries) { |_c| [['Wall of Force', '4:55', 295.3], ['Wall of Force (140)', '4:50', 290.0]] }
      fake.define_singleton_method(:spell_lookup) { |_n| spell }
      fake.define_singleton_method(:macros) { { 140 => 'incant 140' } }
      tm = suite.timers_state
      ids = tm[:rows].filter_map { |r| r[:cmd] }
      expect(ids.size).to eq(2)
      expect(ids.uniq.size).to eq(2)
      l = []
      suite.timers_layers(l, spec.art, tm, 0, 260, 200)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't', root_props: { bare: true })
      tb.composite(key: 'timers', width: 260, height: 200, layers: l)
      expect { tb.build }.not_to raise_error
      expect(suite.instance_variable_get(:@timer_cmds).values_at(*ids)).to eq(['*lode run 140'] * 2) # either one recasts it
      sent = []
      allow(suite).to receive(:do_client) { |c| sent << c }
      own = suite.instance_variable_get(:@own_timers)
      suite.instance_variable_set(:@own_timers, nil)
      suite.handle_region("tmc_#{ids.last}") # the _2 one
      expect(sent).to eq(['*lode run 140'])
    ensure
      suite.instance_variable_set(:@own_timers, own)
    end

    it 'says when the missing spells go at the bottom, and lists them last' do
      fake.define_singleton_method(:missing_entries) { [[101, 'Spirit Defense']] }
      fake.define_singleton_method(:missing_spell_command) { |num| "incant #{num}" }
      fake.define_singleton_method(:show_totals) { true }
      fake.define_singleton_method(:totals_entries) { { grand: [['Grand Total pAS', '745']] } }
      was = suite.settings['timers-hide']
      suite.settings['timers-hide'] = ''
      tm = suite.timers_state
      expect(tm.values_at(:missing_low, :missing_top)).to eq([false, true])
      expect(tm[:rows].last[:sec]).to eq(:totals)
      fake.define_singleton_method(:missing_position) { 'bottom' }
      tm = suite.timers_state
      expect(tm.values_at(:missing_low, :missing_top)).to eq([true, false])
      expect(tm[:rows].last[:sec]).to eq(:missing)
      expect(tm[:rows].count { |r| r[:missing] }).to eq(1)
    ensure
      suite.settings['timers-hide'] = was
    end

    it 'runs nothing for a click on a row whose kind was hidden meanwhile' do
      fake.define_singleton_method(:missing_entries) { [[101, 'Spirit Defense']] }
      fake.define_singleton_method(:missing_spell_command) { |num| "incant #{num}" }
      sent = []
      allow(suite).to receive(:do_client) { |c| sent << c }
      was = suite.settings['timers-hide']
      suite.settings['timers-hide'] = ''
      row = suite.timers_state[:rows].find { |r| r[:missing] }
      suite.settings['timers-hide'] = 'missing'
      suite.timers_state
      suite.handle_region("tmc_#{row[:cmd]}")
      expect(sent).to be_empty
      suite.settings['timers-hide'] = ''
      suite.timers_state
      suite.handle_region("tmc_#{row[:cmd]}")
      expect(sent).to eq(['incant 101'])
    ensure
      suite.settings['timers-hide'] = was
    end

    it 'runs nothing for a click on a row that went as the page was drawn again, never the row now there' do
      missing = [[401, 'Elemental Defense I'], [402, 'Presence']]
      fake.define_singleton_method(:missing_entries) { missing }
      fake.define_singleton_method(:missing_spell_command) { |num| "incant #{num}" }
      sent = []
      allow(suite).to receive(:do_client) { |c| sent << c }
      first = suite.timers_state[:rows].find { |r| r[:missing] }
      missing = [[402, 'Presence']] # 401 came up before the click was handled
      suite.timers_state
      suite.handle_region("tmc_#{first[:cmd]}")
      expect(sent).to be_empty
      now = suite.timers_state[:rows].find { |r| r[:missing] }
      suite.handle_region("tmc_#{now[:cmd]}")
      expect(sent).to eq(['incant 402'])
    end

    it 'scrolls the one-column list to its very end in a short part, headers and all' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact clock])
      suite.settings['timers-hide'] = ''
      suite.timers_scroll(nil)
      suite.timers_state
      20.times { suite.timers_scroll(1) }
      tm = suite.timers_state
      l = []
      suite.timers_layers(l, spec.art, tm, 0, 200, suite.row_px * 3)
      expect(tm[:back]).to eq(suite.timer_list_lines(tm).size - 1) # down to the last line drawn
      l = []
      suite.timers_layers(l, spec.art, tm.merge(back: tm[:back] - 1), 0, 200, suite.row_px * 3)
      expect(l.select { |x| x[:kind] == :label }.map { |x| x[:text].to_s }).to eq(['MISSING SPELLS', 'None'])
    ensure
      suite.timers_scroll(nil)
    end

    it 'hands the browser the end, and keeps only what the bar and color need' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact clock])
      warding, bravery = rows
      expect(warding[:clock][:format]).to eq('clock')
      expect(warding[:clock][:end]).to be_within(3000).of(((Time.now.to_f + 295.3) * 1000).round)
      expect(warding).to include(time: '0:00', time_w: '00:00') # 0:00 once it runs out; sized for 00:00
      expect(warding[:secs]).to eq(300.0)
      expect(warding[:tip]).to match(/\ASpirit Warding I: ends at \d{1,2}:\d\d:\d\d [AP]M - click to track\z/)
      expect(bravery).not_to have_key(:clock)
      expect(rows.first).to eq(warding) # read again a moment later: nothing to redraw
    end

    it 'keeps only the color where the browser runs the bar too' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact clock])
      suite.art = spec.art
      expect(rows.first[:secs]).to eq(600.0)
      expect([700, 601, 600, 101, 100, 3].map { |s| suite.timer_band_secs(s) }).to eq([601.0, 601.0, 600.0, 600.0, 100.0, 100.0])
    end

    it 'runs the bar by the browser clock, a piece at a time, in its color' do
      suite.art = spec.art
      end_ms = ((Time.now.to_f + 55) * 1000).round
      layers = []
      suite.timer_bar(layers, 10, 20, 100, 100.0, { end: end_ms, format: 'clock' })
      pieces = layers.select { |l| l[:kind] == :image }
      expect(pieces.size).to eq(6) # 55 of 100 seconds: six of ten pieces still lit
      expect(pieces.map { |l| l[:tint] }.uniq).to eq([suite::TIMER_RED])
      expect(pieces.map { |l| l[:shown_until] }).to eq((0..5).map { |k| end_ms - k * 10_000 })
      expect(pieces.first).to include(src: spec.art[:solid], x: 10, y: 20, w: 10, h: 2)
      plain = []
      suite.timer_bar(plain, 10, 20, 100, 55.0, nil)
      expect(plain.none? { |l| l[:kind] == :image }).to be(true)
    end

    def timers_page(layers, w, h)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'tm', title: 'TM', root_props: { bare: true })
      tb.composite(key: 'tm', width: w, height: h, layers: layers)
      tb.build
    end

    it 'draws TIMERS with bars however narrow the part and large the text, a bar only where the name has room' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact]) # a stock 5.28 beta
      suite.art = spec.art
      fake.define_singleton_method(:duration_format) { 'compact' }
      fake.define_singleton_method(:category_entries) { |_c| [['Spirit Warding I', '3:56:15', 14_175.0]] }
      tm = suite.timers_state
      expect(tm[:rows].any? { |r| r[:bar] }).to be(true)
      [1.0, 1.5, 2.0, 2.5].each do |size|
        Thread.current[:lode_font] = size
        (60..230).step(2) do |w|
          layers = suite.l6_part_layers('timers', { suite: { timers: tm } }, spec.art, w, 120)
          bad = layers.select { |l| [l[:w], l[:h]].compact.any?(&:negative?) }
          expect(bad).to be_empty, "#{w} px at #{size}: #{bad.first.inspect}"
          expect { timers_page(layers, w, 120) }.not_to raise_error, "#{w} px at #{size}"
        end
      end
      Thread.current[:lode_font] = nil
      wide = suite.l6_part_layers('timers', { suite: { timers: tm } }, spec.art, 400, 120)
      expect(wide.count { |l| l[:kind] == :image && l[:shown_until] }).to be > 0 # where there is room, the bar is there
    ensure
      Thread.current[:lode_font] = nil
    end

    it 'keeps every row of a long list with bars, with fewer pieces to a bar' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact]) # a stock 5.28 beta
      suite.art = spec.art
      fake.define_singleton_method(:duration_format) { 'compact' }
      names = (1..40).map { |i| format('Spell %02d', i) }
      fake.define_singleton_method(:category_entries) { |_c| names.map { |n| [n, '3:56:15', 14_175.0] } }
      tm = suite.timers_state
      h = suite.row_px * 44
      layers = suite.l6_part_layers('timers', { suite: { timers: tm } }, spec.art, 260, h)
      expect(layers.size).to be <= suite::LAYER_LIMIT
      shown = suite.trim(layers).select { |l| l[:kind] == :label }.map { |l| l[:text].to_s }
      expect(names - shown).to be_empty
      pieces = layers.count { |l| l[:kind] == :image && l[:shown_until] }
      expect(pieces).to be_between(40 * 2, 40 * 9) # counted by the browser still, coarser
      expect(suite.instance_variable_get(:@timer_bar_steps)).to be_nil
      expect { timers_page(layers, 260, h) }.not_to raise_error
      # A short list keeps the full bar.
      fake.define_singleton_method(:category_entries) { |_c| [['Spell 01', '3:56:15', 14_175.0]] }
      few = suite.l6_part_layers('timers', { suite: { timers: suite.timers_state } }, spec.art, 260, h)
      expect(few.count { |l| l[:kind] == :image && l[:shown_until] }).to eq(suite::TIMER_BAR_STEPS)
    end

    it 'validates with the bar run by the browser' do
      skip 'this lich-5 checkout cannot hide a layer on the clock' unless suite.rt_clock?

      suite.art = spec.art
      model = spec.busy_model
      expect { spec.build(model) }.not_to raise_error
    end

    it 'counts the Invoker row until the Invoker is here' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact clock])
      fake.const_set(:INVOKER_GO2_CMD, ';go2 invoker')
      status = [:away, 1234]
      fake.define_singleton_method(:invoker_enabled) { true }
      fake.define_singleton_method(:invoker_status) { |*| status }
      fake.define_singleton_method(:invoker_row_value) { |*| status[0] == :here ? 'Here' : '20:34' }
      expect(rows.first).to include(name: 'Invoker', time: '0:00', time_w: '00:00', clock: include(format: 'clock'))
      status = [:here, 600]
      expect(rows.first).to include(name: 'Invoker', time: 'Here')
      expect(rows.first).not_to have_key(:clock)
    end

    it 'keeps the time on the page where the WebUI cannot count it that way' do
      suite.instance_variable_set(:@countdown_formats, %w[seconds compact])
      expect(rows.first).to include(time: '4:55', secs: 296.0)
      expect(rows.first).not_to have_key(:clock)
    end

    it 'steps the seconds by the bar' do
      held = [3.2, 99, 100, 101, 590, 601, 14_000].map { |s| suite.timer_held_secs(s) }
      expect(held).to eq([5.0, 100.0, 100.0, 120.0, 600.0, 900.0, 14_100.0])
      expect(suite.timer_held_secs(Float::INFINITY)).to eq(Float::INFINITY)
      expect(held.map { |s| suite.timer_tone(s) }).to eq([suite::TIMER_RED] * 3 + [suite::TIMER_YELLOW] * 2 + [suite::VALUE] * 2)
    end

    it 'keeps an end that wanders by under two seconds' do
      first = suite.timer_end_ms('x', 100)
      allow(Time).to receive(:now).and_return(Time.at(Time.now.to_f + 1.5))
      expect(suite.timer_end_ms('x', 100)).to eq(first)
      expect(suite.timer_end_ms('x', 110)).not_to eq(first)
    end

    it 'counts down on the row and on the tile' do
      row = { kind: :row, name: 'Spirit Warding I', time: '00:00', secs: 300.0, bar: true, clock: { end: 1_900_000_000_000, format: 'clock' } }
      layers = []
      suite.timer_row(layers, row, 0, 16, 200, false)
      expect(layers.select { |l| l[:countdown] }.map { |l| [l[:countdown], l[:text]] }).to eq([[row[:clock], '00:00']])
      tile = []
      suite.timer_tile(tile, row, 0, 0, 60, 1, 80)
      expect(tile.count { |l| l[:countdown] == row[:clock] }).to eq(1)
    end
  end

  describe "a hotbar button's picture box" do
    # Lich takes no page that names a picture it cannot serve: each has to be a file LODE
    # comes with, or one it draws as it starts (hot_lines).
    def there?(src)
      drawn = suite.hot_lines.map { |name| "/files/t/#{suite::Line.file_name(name)}" }
      drawn.include?(src) || (src.start_with?('/files/p/') && File.file?(File.join(suite::Pictures::DIR, src.delete_prefix('/files/p/'))))
    end

    def sources(state)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'box', title: 'BOX', root_props: { bare: true })
      box = { pos: [10, 10], usual: %w[Kill kill], own: {}, hot: 'hot_kill', rev: 1 }.merge(state)
      lode = suite
      tb.overlay(key: 'page', positioned: true) { lode.hot_box(self, Queue.new, box, 1500, 900, LodeSpec.art) }
      tree = tb.build
      [tree, tree.each.select { |c| c.type.to_s == 'composite' }.flat_map { |c| c.props[:layers] }.filter_map { |l| l[:src] if l[:kind].to_s == 'image' }]
    end

    it 'names only pictures that are there, in every group' do
      tree, shown = sources(picking: true)
      expect(shown.size).to eq(suite.hot_pic_groups.sum { |_, list| list.size })
      expect(shown.size).to be > 250
      expect(shown.reject { |src| there?(src) }).to eq([])
      expect(tree.each.map { |c| c.props[:label] }).to include('Choose Art')
    end

    it 'shows each picture once it is picked, in the box and on the button' do
      suite.hot_pic_set.each_key do |drawn|
        expect(there?(suite.hot_pic_url(LodeSpec.art, drawn))).to be(true), drawn
      end
      _tree, shown = sources(icon: 'p:kill.debuff')
      expect(shown).to eq(['/files/p/hotbar/kill.png'])
    end

    it 'keeps the picture box inside the window, wherever the button is' do
      [[10, 10], [10, 880], [1490, 500]].each do |pos|
        tree, = sources(picking: true, pos: pos)
        top = tree.each.find { |c| c.cid.end_with?('hot_pick') }.placement[:y]
        room = tree.each.find { |c| c.cid.end_with?('hot_pick_scroll') }.props[:max_height]
        expect(top + 70 + room).to be <= 900
        expect(room).to be >= 400
      end
    end

    it 'has no address for a picture there is none of' do
      expect(suite.hot_pic_url(LodeSpec.art, 'nosuch.debuff')).to be_nil
    end

    it 'leaves every icon a button can have with a picture' do
      suite::HOT_ART.each_value do |_, slug, spec|
        name = spec.split('.').first
        expect(slug || suite::HotArt.have?(name) || suite.hot_lines.include?(name)).to be_truthy, name
      end
    end
  end

  describe 'the spells known' do
    after { suite.instance_variable_set(:@hot_known, nil) }

    it 'reads them once, and again after an infomon sync' do
      spells = [double('Spell', num: 101, name: 'Spirit Warding I', type: 'defense', known?: true, mana_cost: 1)]
      stub_const('Spell', double(list: spells))
      infomon = Module.new { def self.sync = :synced }
      stub_const('Lich::Gemstone::Infomon', infomon)
      suite.instance_variable_set(:@hot_known, nil)
      first = suite.hot_known([[1, 'Minor Spiritual']])
      expect(first.first.last.first[:num]).to eq(101)
      allow(suite).to receive(:l6_now).and_return(suite.l6_now + 3600)
      expect(suite.hot_known([[1, 'Minor Spiritual']])).to equal(first)
      expect(infomon.sync).to eq(:synced)
      expect(suite.hot_known([[1, 'Minor Spiritual']])).not_to equal(first)
    end

    it 'has SACRIFICE for a sorcerer, with the essence held, dimmed with no target or when full' do
      st = { target: 'a wendigo', stances: [], own: {} }
      expect(suite.hot_usual_row(st).map { |b| b[:key] }).not_to include('hot_sacrifice')
      row = ->(more) { suite.hot_usual_row(st.merge(more)).find { |b| b[:key] == 'hot_sacrifice' } }
      expect(row.(essence: 3)).to include(under: 'essence 3/5', dim: false, tip: 'Sacrifice a wendigo: shadow essence 3 of 5')
      expect(row.(essence: 5)).to include(under: 'full 5/5', dim: true)
      expect(row.(essence: 0, target: nil)).to include(dim: true)
      expect(suite.hot_bar_of('hot_sacrifice')).to eq('hotbar')
      expect(row.(essence: 3)[:drawn]).to eq('sacrifice.debuff')
      expect(suite.hot_pic_groups.flat_map(&:last)).to include(['sacrifice.debuff', 'Sacrifice'])
      allow(suite).to receive_messages(shadow_essence: 4, hot_own: {}, hot_stance: 'offensive')
      stub_const('Char', double(stance: 'Guarded'))
      expect(suite.hot_row_state(nil, nil)).to include(essence: 4)
      expect(suite::HotArt.have?('sacrifice')).to be(true)
    end

    it 'sacrifices the target by its number, and sends nothing without one' do
      sent = []
      allow(suite).to receive(:do_client) { |c| sent << c }
      allow(suite).to receive(:msg)
      allow(suite).to receive(:hot_own).and_return({})
      allow(suite).to receive(:hot_targets).and_return([double(id: '77'), nil], [nil, nil])
      2.times { suite.hot_press('hot_sacrifice') }
      expect(sent).to eq(['sacrifice #77'])
      expect(suite).to have_received(:msg).once
    end

    it 'counts shadow essence for sorcerers only, and shows it among the effects as a count' do
      stub_const('Resources', double(shadow_essence: 7))
      stub_const('Stats', double(prof: 'Sorcerer'))
      expect(suite.shadow_essence).to eq(5)
      stub_const('Stats', double(prof: 'Wizard'))
      expect(suite.shadow_essence).to be_nil
      four, full = [4, 5].map { |n| suite.shadow_essence_effect(n) }
      expect(four).to include(name: 'Shadow Essence', time: '4/5', color: :sorcerer, lich: 'shadow_essence')
      expect(four[:ring]).to be < suite::Icons::RING_STEPS
      expect(full).to include(time: '5/5', color: :stun, ring: suite::Icons::RING_STEPS)
      expect(suite::Pictures.have?('status', 'shadow_essence')).to be(true)
    end

    it 'has the new name of a spell the game renamed, whether Lich has caught up or not' do
      name = ->(num, was) { suite.hot_spell_name(double('Spell', num: num, name: was)) }
      expect([name.(707, 'Eye Spy'), name.(725, 'Minor Summoning'), name.(730, 'Animate Dead')])
        .to eq(['Minor Summoning', 'Major Summoning', 'Glimpse of Misfortune'])
      expect([name.(707, 'Minor Summoning'), name.(701, 'Blood Burst')]).to eq(['Minor Summoning', 'Blood Burst'])
      expect(suite.hot_use(730)).to eq('debuff')
    end

    it 'has Time Stop and Solace, which are not cast with INCANT' do
      expect(suite::HOT_UNLISTED.values_at(550, 1140).map(&:name)).to eq(['Time Stop', 'Solace'])
      expect([550, 1140].map { |n| suite::HotArt.have?(suite::HOT_SPELL_DRAWN[n].split('.').first) }).to eq([true, true])
      expect([550, 1140].map { |n| suite.hot_use(n) }).to eq(%w[stun alien])
      sent = []
      line = ['']
      allow(suite).to receive(:do_client) { |c| sent << c }
      allow(suite).to receive(:msg)
      allow(suite).to receive(:prompt_text) { line[0] }
      allow(suite).to receive(:prompt_set) { |t| line[0] = t }
      [550, 701, 1140].each { |n| suite.hot_spell_press(n) }
      expect(sent).to eq(['stop time', 'incant 701', 'prepare 1140'])
      allow(suite).to receive(:hot_own).and_return({})
      suite.hot_press('hot_s_550')
      expect(sent.last).to eq('stop time')
      expect(suite.hot_usual('hot_s_550')).to eq(['550', 'stop time'])
      expect(line[0]).to eq('cast ')
      line[0] = 'say hold on'
      suite.hot_spell_press(1140)
      expect(line[0]).to eq('say hold on')
    end

    it 'has a spell Lich does not list yet, by its circle ranks, until Lich lists it' do
      known = lambda do |ranks, list|
        stub_const('Spell', double(list: list))
        stub_const('Lich::Gemstone::Spells', double(sorcerer: ranks, majorelemental: 0, empath: 0))
        stub_const('XMLData', double(level: 100))
        suite.instance_variable_set(:@hot_known, nil)
        suite.hot_known([[7, 'SORCERER']]).flat_map(&:last)
      end
      expect(known.(50, [])).to match([hash_including(num: 750, name: 'Summon Horde', cost: 50)])
      expect(known.(49, [])).to be_empty
      listed = double('Spell', num: 750, name: 'Horde', type: 'utility', known?: true, mana_cost: 60)
      expect(known.(50, [listed])).to match([hash_including(num: 750, name: 'Horde', cost: 60)])
      expect(known.(50, [double('Spell', num: 750, name: 'Horde', type: 'utility', known?: false)])).to be_empty
      expect(suite::HotArt.have?(suite::HOT_SPELL_DRAWN[750].split('.').first)).to be(true)
    end

    it 'draws the essence held first among the effects, none at 0, and none with its switch off' do
      %w[checkdead checkkneeling checkprone checksitting checkhidden].each { |c| allow(suite).to receive(c.to_sym).and_return(false) }
      allow(suite).to receive(:lichwindows).and_return({})
      stub_const('Spell', double(:[] => nil))
      stub_const('Stats', double(prof: 'Sorcerer'))
      %w[Buffs Debuffs Cooldowns].each { |n| stub_const("Effects::#{n}", double(to_h: {})) }
      names = lambda do |held, on|
        stub_const('Resources', double(shadow_essence: held))
        allow(suite).to receive(:settings).and_return({ 'display-shadow-essence' => on })
        suite.effects_state.map { |e| [e[:name], e[:time]] }
      end
      expect([names.(2, true), names.(0, true), names.(2, false)]).to eq([[['Shadow Essence', '2/5']], [], []])
    end

    it 'turns its switch on once in saved settings, and leaves it off after that' do
      was = suite.instance_variable_get(:@settings)
      on = lambda do |saved|
        stub_const('Lode::CharSettings', { settings: saved })
        suite.instance_variable_set(:@settings, nil)
        suite.settings['display-shadow-essence']
      end
      expect(on.({ 'display-shadow-essence' => false, 'defaults-rev' => 6 })).to be(true)
      expect(suite.settings['defaults-rev']).to eq(7)
      expect(on.({ 'display-shadow-essence' => false, 'defaults-rev' => 7 })).to be(false)
    ensure
      suite.instance_variable_set(:@settings, was)
    end

    it 'asks the game for shadow essence only for a sorcerer' do
      asked = []
      stub_const('Lich::Util', Module.new.tap { |m| m.define_singleton_method(:quiet_command_xml) { |c, *| asked << c } })
      allow(suite).to receive_messages(settings: { 'display-shadow-essence' => true, 'bar-lum' => false }, bar_group_on?: false, resources_known?: true)
      %w[Wizard Sorcerer].each do |prof|
        stub_const('Stats', double(prof: prof))
        suite.periodic_checks
      end
      expect(asked).to eq(['resource'])
    end
  end

  describe 'the magic hotbar between checks' do
    let(:now) { [100.0] }
    let(:known) { [] }

    it 'gives a circle a bar of its own: off the magic bar while that bar shows, with its own icon size' do
      stub_const('Stats', double(prof: 'Empath'))
      groups = [['11', 'EMPATH'], ['2', 'MAJOR SPIRIT'], ['1', 'MINOR SPIRIT']].map do |id, title|
        { id: id, title: title, folded: false, count: 1, spells: [{ key: "s#{id}01", top: "#{id}01", kind: :buff }], mine: [] }
      end
      allow(suite).to receive_messages(hot_known: [:any], hot_magic_groups_held: groups + [{ id: 'own', title: 'MY BUTTONS', spells: [], mine: [] }],
                                       hot_own: {}, hot_key_names: {}, hot_moving: nil, hot_look: {})
      board = ->(*ids) { { rects: ids.to_h { |id| [id, [0, 0, 100, 100]] } } }
      ids = ->(st) { st[:groups].map { |g| g[:id] } }
      expect(ids.call(suite.hotmagic_state(board.call('hotmagic')))).to eq(%w[11 2 1 own])
      expect(suite.hotmagic_state(board.call('hotmagic'), 'hotmagic2')).to be_nil
      both = board.call('hotmagic', 'hotmagic2')
      expect(ids.call(suite.hotmagic_state(both))).to eq(%w[11 1 own])
      expect(ids.call(suite.hotmagic_state(both, 'hotmagic2'))).to eq(['2'])
      all = board.call('hotmagic', 'hotmagic2', 'hotmagic3')
      expect(ids.call(suite.hotmagic_state(all))).to eq(%w[11 own])
      expect(ids.call(suite.hotmagic_state(all, 'hotmagic3'))).to eq(['1'])
      expect(ids.call(suite.hotmagic_state(board.call('hotmagic3'), 'hotmagic3'))).to eq(['1'])
      stub_const('Stats', double(prof: 'Nobody'))
      expect(suite.hotmagic_state(both, 'hotmagic2')[:none]).to match(/no circle/)
      expect(suite.hot_bars_in('hotmagic2')).to eq(['hotmagic'])
      expect(suite::HOT_SPLITS - suite::L6_IDS).to be_empty
      suite::HOT_SPLITS.each { |part| expect(suite.l6_default(part).size).to eq(4) }
      spells = [{ num: 201, name: 'Calm', kind: :ward, on: false, time: nil, cost: 1, type: 'defense' }]
      draw = lambda do |part|
        [].tap { |l| suite.hotmagic_layers(l, spec.art, { look: { title: true }, groups: [{ id: '2', title: 'MAJOR SPIRIT', spells: spells }] }, 300, part) }
      end
      said = ->(l) { l.filter_map { |ly| ly[:text] } }
      expect(said.call(draw.call('hotmagic'))).to include('MAGIC')
      own = draw.call('hotmagic2')
      expect(said.call(own)).not_to include('MAGIC')
      expect(said.call(own).join).to include('MAJOR SPIRIT')
      expect(own.map { |ly| ly[:key].to_s }).to include('hot_c_2', 'hot_s_201')
    end

    before do
      stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:mana) { 50 } })
      %w[Spells Buffs Cooldowns].each { |n| stub_const("Effects::#{n}", double(to_h: {})) }
      allow(suite).to receive(:l6_now) { now[0] }
      allow(suite).to receive(:hot_magic_groups) { [{ id: 'x', at: now[0] }] }
      suite.instance_variable_set(:@hot_groups_held, nil)
      suite.instance_variable_set(:@hot_cools, nil)
    end

    it 'keeps the buttons for a second while nothing they show changes' do
      first = suite.hot_magic_groups_held(known, {})
      now[0] += 0.5
      expect(suite.hot_magic_groups_held(known, {})).to equal(first)
      now[0] += 0.6
      expect(suite.hot_magic_groups_held(known, {})).not_to equal(first)
      expect(suite).to have_received(:hot_magic_groups).twice
    end

    it 'builds them again at once when mana, a spell or a setting changes' do
      suite.hot_magic_groups_held(known, {})
      stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:mana) { 40 } })
      suite.hot_magic_groups_held(known, {})
      stub_const('Effects::Cooldowns', double(to_h: { 'Spell' => 1 }))
      suite.hot_magic_groups_held(known, {})
      suite.settings['hot-magic-folded'] = ['1']
      suite.hot_magic_groups_held(known, {})
      expect(suite).to have_received(:hot_magic_groups).exactly(4).times
    ensure
      suite.settings.delete('hot-magic-folded')
    end

    it 'builds them every time while a button flashes ready' do
      suite.instance_variable_set(:@hot_cools, { 101 => { ends: 1.0, seen: 1.0, ready: 99.0 } })
      2.times { suite.hot_magic_groups_held(known, {}) }
      expect(suite).to have_received(:hot_magic_groups).twice
    ensure
      suite.instance_variable_set(:@hot_cools, nil)
    end
  end

  describe 'the fill order' do
    let(:list) { %w[a b c d e] }

    after { suite.apply_icon_sizes(spec.busy_model) }

    def at(placed) = placed.to_h { |it, _, c, r| [it, [c, r]] }

    it 'fills row by row, or down each column in turn' do
      across, = suite.grid_place(list, 2, 3, false)
      expect(at(across)).to eq('a' => [0, 0], 'b' => [1, 0], 'c' => [0, 1], 'd' => [1, 1], 'e' => [0, 2])
      down, = suite.grid_place(list, 2, 3, true)
      expect(at(down)).to eq('a' => [0, 0], 'b' => [0, 1], 'c' => [0, 2], 'd' => [1, 0], 'e' => [1, 1])
      expect(down.map { |_, i, *| i }.sort).to eq([0, 1, 2, 3, 4])
    end

    it 'scrolls a column-filled list a row at a time and keeps the last place for +N' do
      ten = (0...10).to_a
      placed, first, total = suite.grid_place(ten, 2, 3, true, scroll_id: 'spec', scroll: 1)
      expect([first, total]).to eq([1, 5])
      expect(at(placed)).to eq(1 => [0, 0], 2 => [0, 1], 3 => [0, 2], 6 => [1, 0], 7 => [1, 1], 8 => [1, 2])
      short, = suite.grid_place((0...7).to_a, 2, 3, true)
      expect(short.size).to eq(5)
      expect(at(short).values).not_to include([1, 2])
    end

    it 'puts a hotbar\'s buttons down each column when it fills top to bottom' do
      suite.apply_icon_sizes(spec.busy_model(fill: { 'hotbar' => 'down' }))
      expect((0...5).map { |i| suite.hot_cell('hotbar', i, 3, 5) }).to eq([[0, 0], [0, 1], [1, 0], [1, 1], [2, 0]])
      expect((0...5).map { |i| suite.hot_cell('hotmagic', i, 3, 5) }).to eq([[0, 0], [1, 0], [2, 0], [0, 1], [1, 1]])
    end

    it 'puts each kind of timer tiles down its columns' do
      expect(suite.timer_down(list, 3)).to eq([%w[a c e], %w[b d]])
    end

    it 'spreads each kind of timer across the columns under its own heading' do
      row = ->(name) { { kind: :row, sec: :spells, name: name, time: '4:55', secs: 295, tip: name } }
      tm = { live: true, rows: [row.('Spirit Warding I'), row.('Bravery'), row.('Heroism')], hide: %i[buffs cooldowns debuffs missing] }
      l = []
      suite.timer_columns_across(l, tm, 0, 400, 200, 2)
      names = l.select { |x| x[:kind] == :label }.to_h { |x| [x[:text].to_s, [x[:x], x[:y]]] }
      expect(names['Spirit Warding I'][1]).to eq(names['Bravery'][1])
      expect(names['Bravery'][0]).to be > names['Spirit Warding I'][0]
      expect(names['Heroism'][1]).to be > names['Bravery'][1]
    end

    it 'heads each kind in the one-column list, as the columns do, and keeps the totals' do
      row = ->(name, sec) { { kind: :row, sec: sec, name: name, time: '5s', secs: 5, tip: name } }
      tm = { live: true, hide: %i[spells debuffs],
             rows: [row.('Blessings', :buffs), row.('Crusher', :buffs), row.('Bite', :cooldowns),
                    { kind: :head, text: 'Missing Spells', sec: :missing }, row.('307 Benediction', :missing).merge(missing: true),
                    { kind: :stat, text: 'Kills', value: '3', sec: :totals }] }
      l = []
      suite.timers_layers(l, spec.art, tm, 0, 200, 400)
      texts = l.select { |x| x[:kind] == :label }.sort_by { |x| x[:y] }.map { |x| x[:text].to_s }
      heads = texts.grep(/\A(BUFFS|COOLDOWNS|MISSING SPELLS|ACTIVE SPELLS|DEBUFFS)/)
      expect(heads).to eq(['BUFFS  2', 'COOLDOWNS  1', 'MISSING SPELLS  1'])
      expect(texts.index('Crusher')).to be < texts.index('COOLDOWNS  1')
      expect(texts).not_to include('Missing Spells')
      expect(texts).to include('Kills')
    end

    describe 'with the missing spells at the bottom' do
      let(:tm) do
        row = ->(name, sec, **more) { { kind: :row, sec: sec, name: name, time: '5s', secs: 5, tip: name, **more } }
        { live: true, missing_low: true,
          rows: [row.('Heroism', :spells), row.('Crusher', :buffs), { kind: :stat, text: 'Kills', value: '3', sec: :totals },
                 { kind: :head, text: 'Missing Spells', sec: :missing }, row.('Benediction', :missing, missing: true), row.('Strength', :missing, missing: true)] }
      end

      # The top of each word drawn, in a part h tall.
      def tops(how, timers, h)
        l = []
        case how
        when :list then suite.timers_layers(l, spec.art, timers, 2, 200, h)
        when :columns then suite.timer_columns(l, timers, 2, 440, h, 2)
        when :across then suite.timer_columns_across(l, timers, 2, 440, h, 2)
        when :tiles then suite.timer_tiles(l, timers, 2, 600, h)
        end
        l.select { |x| x[:kind] == :label }.to_h { |x| [x[:text].to_s, x[:y]] }
      end

      it 'ends them at the foot of the part, in every way it is drawn' do
        rh = suite.row_px
        foot = 2 + 600
        last = { list: 'Strength', columns: 'Strength', across: 'Strength', tiles: 'Strength' }
        last.each do |how, name|
          at = tops(how, tm, 600)
          under = how == :tiles ? rh * 2 + 5 : rh # a tile: its name, the time under it and a gap
          expect(at[name] + under).to eq(foot), "#{how}: #{at}"
          head = at.keys.grep(/\AMISSING SPELLS|\AMissing Spells/).first
          expect(at[head]).to be > at['Crusher'] + 400
          expect(at['Heroism']).to be < 100
          plain = tops(how, tm.merge(missing_low: false), 600)
          expect(plain[name]).to be < 300
        end
      end

      it 'starts with them when they go at the top, in the list and in both kinds of columns' do
        high = tm.merge(missing_low: false, missing_top: true)
        %i[list columns across].each do |how|
          at = tops(how, high, 600)
          expect(at['MISSING SPELLS  2']).to eq(2), "#{how}: #{at}"
          expect(at['Benediction']).to eq(2 + suite.row_px)
        end
        expect(tops(:list, high, 600)['ACTIVE SPELLS  1']).to eq(2 + (suite.row_px * 3))
        none = high.merge(rows: high[:rows].reject { |r| r[:sec] == :missing })
        at = tops(:list, none, 600)
        expect(at['ACTIVE SPELLS  1']).to eq(2) # nothing missing: no empty heading above the timers
        expect(at['MISSING SPELLS']).to be > at['Crusher']
        hidden = high.merge(hide: %i[missing])
        expect(tops(:list, hidden, 600).keys.grep(/MISSING/)).to eq([])
      end

      it 'puts them under the totals, and right after the rest when the list is longer than the part' do
        at = tops(:list, tm, 600)
        expect(at['Kills']).to be < at['MISSING SPELLS  2']
        lines = suite.timer_list_lines(tm)
        tall = lines.sum { |r| suite.timer_line_h(r) }
        expect(tops(:list, tm, tall)['Strength']).to eq(2 + tall - suite.row_px) # just fits: no gap
        long = tops(:list, tm.merge(back: lines.size - 4), suite.row_px * 5)
        expect(long['MISSING SPELLS  2']).to eq(long['Kills'] + suite.row_px)
      end

      it 'keeps them at the foot of their own column while another is longer than the part, scrolled or not' do
        many = (1..60).map { |i| { kind: :row, sec: :spells, name: "Spell #{i}", time: '5s', secs: 5, tip: 't' } }
        busy = tm.merge(rows: many + tm[:rows])
        at = tops(:columns, busy, 600)
        expect(at['Strength'] + suite.row_px).to eq(602)
        scrolled = tops(:columns, busy.merge(back: 20), 600)
        expect(scrolled['Strength']).to eq(at['Strength'])
        expect(scrolled.keys).to include('Spell 30').and(satisfy { |words| !words.include?('Spell 2') })
      end
    end

    it 'is saved for each part, with the usual one where nothing was picked' do
      suite.settings.delete('players-fill')
      expect(suite.fill_view).to include('players' => 'across', 'timers' => 'auto')
      suite.fill_set('players', 'down')
      expect(suite.settings['players-fill']).to eq('down')
      suite.fill_set('players', 'auto') # only timers fill as they fit
      expect(suite.settings['players-fill']).to eq('down')
      expect(suite.settings_value('players-fill')).to eq('down')
      suite::FILL_PARTS.each do |id, usual|
        expect(suite::DEFAULT_SETTINGS["#{id}-fill"]).to eq(usual)
        expect(suite::PART_SWITCHES[id]["#{id}-fill"]).to eq(usual)
      end
    ensure
      suite.settings['players-fill'] = 'across'
    end

    it 'validates with every part filled top to bottom' do
      down = suite::FILL_PARTS.keys.to_h { |id| [id, 'down'] }
      expect { spec.build(spec.busy_model(fill: down)) }.not_to raise_error
      expect { spec.build(spec.busy_model(fill: down.merge('timers' => 'across'))) }.not_to raise_error
    end
  end

  describe 'a list that starts from the bottom' do
    let(:creatures) { spec.busy_model[:suite][:creatures] }

    after do
      suite.apply_icon_sizes(spec.busy_model)
      suite.settings['creatures-bottom'] = false
    end

    def drawn(c, low, w: 300)
      suite.apply_icon_sizes(spec.busy_model(fill_bottom: low ? ['creatures'] : []))
      l = []
      opts = suite::L3_WIDE.merge(col_w: w, creatures: 8)
      suite.creatures_layers(l, spec.art, { creatures: c }, 0, opts, w: w, cols: 1, scroll: 0, across: true)
      l.select { |x| x[:kind] == :region }.to_h { |x| [x[:key], x[:y1]] }
    end

    it 'puts the target at the very bottom and the first creature just over it' do
      top = drawn(creatures, false)
      expect(top['tgt_1']).to be < top['tgt_2']
      expect(top['tgt_2']).to be < top['tgt_3']
      low = drawn(creatures, true)
      expect(low['tgt_1']).to be > low['tgt_2']
      expect(low['tgt_2']).to be > low['tgt_3']
      expect(low['tgt_3']).to be > low['loot_4']
      expect(low['tgt_1']).to be > top['tgt_3']
    end

    it 'scrolls the other way with the wheel' do
      suite.list_max['creatures'] = 5
      suite.list_tops['creatures'] = 3
      suite.settings['creatures-bottom'] = true
      suite.list_scroll('creatures', 100)
      expect(suite.list_tops['creatures']).to be < 3
      suite.settings['creatures-bottom'] = false
      suite.list_scroll('creatures', 100)
      suite.list_scroll('creatures', 100)
      expect(suite.list_tops['creatures']).to be > 0
    ensure
      suite.list_tops['creatures'] = 0
    end

    it 'is a switch of its own, back off with the part\'s reset' do
      suite.bottom_set('players', true)
      expect(suite.bottom_view).to eq(['players'])
      expect(suite.settings_value('players-bottom')).to be(true)
      expect(suite::PART_SWITCHES['players']['players-bottom']).to eq('false')
      expect(suite::DEFAULT_SETTINGS['players-bottom']).to be(false)
      suite.bottom_set('timers', true) # not a list that starts from the bottom
      expect(suite.settings).not_to have_key('timers-bottom')
    ensure
      suite.settings['players-bottom'] = false
    end

    it 'validates with every list starting from the bottom' do
      expect { spec.build(spec.busy_model(fill_bottom: suite::BOTTOM_PARTS)) }.not_to raise_error
    end
  end

  describe 'the onslaught and bounty lines' do
    let(:long) { [['Next Onslaught - 6:54 from now, in the Vaalor area', :gold, nil], ['Report to Guard', :plain, nil]] }

    it 'lets CREATURES and PLAYERS do without their heading, each by a switch that starts on, and gives the rows its room' do
      m = spec.busy_model
      draw = lambda do |id, off|
        model = m.merge(l6: (m[:l6] || {}).merge(headless: off))
        suite.apply_icon_sizes(model)
        suite.l6_part_layers(id, model, spec.art, 400, 300)
      end
      said = ->(l) { l.select { |ly| ly[:kind] == :label }.map { |ly| ly[:text].to_s } }
      expect(suite::HEAD_PARTS.values.map { |key| suite::DEFAULT_SETTINGS[key] }).to eq([true, true])
      with = draw.('players', [])
      bare = draw.('players', ['players'])
      expect(said.(with).grep(/\APLAYERS/)).not_to be_empty
      expect(said.(bare).grep(/\APLAYERS/)).to be_empty
      where = ->(l) { l.select { |ly| ly[:kind] == :label && !ly[:text].to_s.start_with?("PLAYERS") }.map { |ly| ly[:y] }.min }
      expect(where.(with) - where.(bare)).to eq(suite.title_px)
      expect(draw.('creatures', ['players'])).to eq(draw.('creatures', [])) # each its own
      with = draw.('creatures', [])
      bare = draw.('creatures', ['creatures'])
      expect(said.(with)).to include('CREATURES')
      expect(with.map { |ly| ly[:key] }).to include('cw_names')
      expect(said.(bare)).not_to include('CREATURES')
      expect(bare.map { |ly| ly[:key] }).not_to include('cw_names')
      expect(bare.map { |ly| ly[:key] }.grep(/\Atip_count_/)).to be_empty
      rows = ->(l) { l.select { |ly| ly[:kind] == :region && !ly[:key].to_s.match?(/\A(?:cw_names|tip_count_)/) }.map { |ly| ly[:y1] }.min }
      suite.apply_icon_sizes(m)
      expect(rows.(with) - rows.(bare)).to eq(suite.cr_head_h)
      suite.part_head_set('players', false)
      expect([suite.headless_view, suite.l6_view[:headless]]).to eq([['players'], ['players']])
      suite.part_head_set('hands', false) # not a part with the switch
      expect(suite.headless_view).to eq(['players'])
    ensure
      suite.settings['players-head'] = true
      suite.apply_icon_sizes(spec.busy_model)
    end

    it 'wrap in a narrow part, never past its edge, and push the list down' do
      suite.apply_icon_sizes(spec.busy_model)
      info = suite.cr_info(long, 140)
      expect(info[0][0].size).to be > 1
      expect(info[1][0]).to eq(['Report to Guard'])
      expect(suite.cr_info_extra(long, 140)).to be > 0
      expect(suite.cr_info_extra(long, 900)).to eq(0)
      l = []
      c = spec.busy_model[:suite][:creatures].merge(lines: long)
      suite.creatures_layers(l, spec.art, { creatures: c }, 0, suite::L3_WIDE.merge(col_w: 140, creatures: 8), w: 140, scroll: 0)
      words = l.select { |x| x[:kind] == :label && long[0][0].include?(x[:text].to_s) && !x[:text].to_s.empty? }
      expect(words.map { |x| x[:text] }.join(' ')).to eq(long[0][0])
      expect(words.all? { |x| x[:x] + x[:w] <= 140 }).to be(true)
      first_row = lambda do |lines|
        k = []
        c2 = spec.busy_model[:suite][:creatures].merge(lines: lines)
        suite.creatures_layers(k, spec.art, { creatures: c2 }, 0, suite::L3_WIDE.merge(col_w: 140, creatures: 8), w: 140, scroll: 0)
        k.find { |x| x[:key] == 'tgt_1' }[:y1]
      end
      expect(first_row.(long)).to be > first_row.([['Short', :gold, nil], ['Report to Guard', :plain, nil]])
    end
  end

  describe 'a creature row\'s statuses' do
    let(:troll) { spec.busy_model[:suite][:creatures][:list].first }

    def row(width)
      layers = []
      opts = suite::L3_WIDE.merge(col_w: width)
      suite.in_window('creatures') { suite.creature_row(layers, spec.art, troll, 0, suite.cr_h(opts[:creature_h]), opts) }
      layers
    end

    it 'shrinks them to fit every one, and counts what still does not fit' do
      suite.apply_icon_sizes(spec.busy_model)
      Thread.current[:lode_status] = 'icons'
      px = suite.list_px(:creatures)
      badges = ->(l) { l.select { |x| x[:kind] == :image && x[:w] < px + 1 } }
      wide = row(600)
      expect(badges.(wide).size).to eq(LodeSpec::STATUSES.size)
      expect(badges.(wide).map { |x| x[:w] }.uniq).to eq([px])
      middling = row(230)
      expect(badges.(middling).size).to eq(LodeSpec::STATUSES.size)
      expect(badges.(middling).first[:w]).to be < px
      narrow = row(120)
      more = narrow.find { |x| x[:kind] == :label && x[:text].to_s.start_with?('+') }
      expect(more).not_to be_nil
      expect(badges.(narrow).size + more[:text].delete('+').to_i).to eq(LodeSpec::STATUSES.size)
      expect(narrow.select { |x| x[:w] }.map { |x| x[:w] }.min).to be >= 0
    ensure
      Thread.current[:lode_status] = nil
    end

    it 'fits as large as the icon size asks, smaller only when it must' do
      expect(suite.creature_badge_fit(3, 24, 200, 26)).to eq([24, 8, 1, 3])
      size, _, _, keep = suite.creature_badge_fit(8, 24, 100, 26)
      expect([size < 24, keep]).to eq([true, 8])
      expect(suite.creature_badge_fit(50, 24, 40, 26)[0]).to eq(suite::CREATURE_BADGE_MIN)
      expect(suite.creature_badge_fit(4, 24, -10, 26)[1, 3]).to eq([0, 2, 0])
    end
  end

  describe 'two characters drawing the same picture' do
    let(:dir) { Dir.mktmpdir('lode-two') }
    let(:path) { File.join(dir, 'p.png') }

    after { FileUtils.rm_rf(dir) }

    it 'lets both finish, and leaves one whole picture and nothing else' do
      writers = 6.times.map { Thread.new { 15.times { suite::Art.png(path, 8, 8) { [1, 2, 3, 4] } } } }
      expect { writers.each(&:value) }.not_to raise_error
      expect(Dir.children(dir)).to eq(['p.png'])
      expect(File.binread(path)[0, 8]).to eq("\x89PNG\r\n\x1a\n".b)
    end

    it 'takes the other one\'s picture when its own is refused, and still fails when there is none' do
      allow(File).to receive(:rename).and_wrap_original do |_m, _from, to|
        File.binwrite(to, 'theirs') # the other character's LODE got there first, and holds the file
        raise Errno::EACCES
      end
      expect { suite::Art.place(path, 'mine') }.not_to raise_error
      expect(File.binread(path)).to eq('theirs')
      expect(Dir.children(dir)).to eq(['p.png'])
      allow(File).to receive(:rename).and_raise(Errno::EACCES)
      expect { suite::Art.place(File.join(dir, 'q.png'), 'mine') }.to raise_error(Errno::EACCES)
      expect(Dir.children(dir)).to eq(['p.png'])
    end

    it 'names its unfinished file after the process and the thread' do
      names = []
      allow(File).to receive(:binwrite).and_wrap_original { |m, name, *rest| names << File.basename(name); m.call(name, *rest) }
      suite::Art.place(path, 'x')
      expect(names).to eq(["p.png.#{Process.pid}-#{Thread.current.object_id}.tmp"])
    end
  end

  describe 'a page Lich refuses' do
    before do
      allow(suite).to receive(:msg)
      allow(Lich).to receive(:log)
      suite.instance_variable_set(:@refused, nil)
    end

    after { suite.instance_variable_set(:@refused, nil) }

    it 'leaves the last page up and LODE running, and says why once a minute' do
      api = double('api')
      stub_const('Lich::API', api)
      allow(api).to receive(:webui_refresh).and_raise(Lich::WebUI::SchemaViolationError, 'w must be >= 0')
      expect(3.times.map { suite.redraw(:page) }).to eq([false, false, false])
      expect(suite).to have_received(:msg).with(/could not draw its window \(w must be >= 0\).*may look frozen/).once
      suite.instance_variable_get(:@refused)[1] -= suite::REFUSED_EVERY + 1
      suite.redraw(:page)
      expect(suite).to have_received(:msg).with(/could not draw/).twice
      allow(api).to receive(:webui_refresh).and_return(nil)
      expect(suite.redraw(:page)).to be(true)
      expect(suite.instance_variable_get(:@refused)).to be_nil
      allow(api).to receive(:webui_refresh).and_raise(Lich::WebUI::Error, 'image source is not a registered served file (owner=lode field=src)')
      expect(suite.redraw(:page)).to be(false) # a picture that is not there
      allow(api).to receive(:webui_refresh).and_raise(Lich::WebUI::Error, 'page is closed')
      expect { suite.redraw(:page) }.to raise_error(Lich::WebUI::Error)
      allow(api).to receive(:webui_refresh).and_raise(IOError, 'closed')
      expect { suite.redraw(:page) }.to raise_error(IOError) # anything else still ends it
    end

    it 'is how the loop draws, after the first page' do
      body = LodeSpec::CODE[/^  def self\.run\n.*?^  end\n/m]
      expect(body.scan('Lich::API.webui_refresh(page)').size).to eq(1)
      expect(body.scan('redraw(page)').size).to be >= 15
    end
  end

  describe 'a pickpocket' do
    before do
      stub_const('XMLData', double(room_id: 228, room_title: '[Town Square]'))
      suite.instance_variable_set(:@disarm_named, nil)
    end

    it 'who gets something is noted, and one who gets nothing is not' do
      got = suite.disarm_scan("You notice a gremlock reach into your cloak and remove a gold ring.\n")
      expect(got.map { |e| e.values_at(0, 1, 2, -1) }).to eq([[:disarm, :new, 'gold ring', 'stolen']])
      expect(suite.disarm_scan("You notice a gremlock reach into your pockets and remove nothing.\n")).to be_empty
      expect(suite.disarm_scan("You notice a gremlock reach into your cloak and remove nothing of note, a rusty nail.\n").size).to eq(0)
      expect(suite.disarm_scan("You notice a gremlock reach into your cloak and remove a nothingness shard.\n").size).to eq(1)
    end
  end

  describe 'the icon' do
    let(:dir) { Dir.mktmpdir('lode_icon_spec') }

    after { FileUtils.rm_rf(dir) }

    it 'writes the PNG once' do
      expect(suite::AppIcon.ensure(dir)).to be(true)
      expect(File.binread(File.join(dir, suite::AppIcon::FILE))[0, 8]).to eq("\x89PNG\r\n\x1a\n".b)
      expect(suite::AppIcon.ensure(dir)).to be(false)
    end

    it 'is asked for only where the WebUI lets a page name its icon' do
      stub_const('Lich::WebUI::Contract', double(schema: { properties: { title: {} } }))
      expect(suite::AppIcon.page_icon?).to be(false)
      stub_const('Lich::WebUI::Contract', double(schema: { properties: { title: {}, icon: {} } }))
      expect(suite::AppIcon.page_icon?).to be(true)
    end
  end

  describe 'whose room it is, in a room that never finishes arriving (the character manager)' do
    let(:creatures) { Object.const_get(:LodeCreatures) }
    let(:claim) do
      Module.new do
        const_set(:Lock, Mutex.new)
        @mine = true
        def self.mine? = self::Lock.synchronize { @mine }
      end
    end

    before { stub_const('Lich::Claim', claim) }

    it 'answers at once while Lich holds the claim, and rightly once it lets go' do
      expect(creatures.claim_owned_room?).to be(true)
      release = Queue.new
      held = Queue.new
      holder = Thread.new { claim::Lock.synchronize { held << 1; release.pop } }
      held.pop
      asked = Thread.new { creatures.claim_owned_room? }
      done = asked.join(2)
      asked.kill
      release << 1
      holder.join
      expect(done).not_to be_nil
      expect(asked.value).to be(false)
      expect(creatures.claim_owned_room?).to be(true)
      expect(claim::Lock.locked?).to be(false)
    end

    it 'asks Lich for it nowhere else, where it would wait' do
      files = Dir[File.expand_path('../../scripts/lode/**/*.rb', __dir__)]
      waits = files.select { |f| File.readlines(f).any? { |l| l !~ /^\s*#/ && l.match?(/Claim\.(?:mine|current|checked)\?/) } }
      expect(files.size).to be > 50
      expect(waits).to be_empty
    end
  end

  describe 'a background of its own for a part' do
    let(:navy) { '#102040' }
    let(:rgb) { { r: 16, g: 32, b: 64, a: 1.0 } }

    around do |example|
      was = Marshal.load(Marshal.dump(suite.settings))
      example.run
    ensure
      suite.settings.replace(was)
      suite.instance_variable_set(:@dialog, nil)
    end

    before { allow(suite).to receive(:save_settings) }

    def board(**more)
      spec.build(spec.busy_model(l6: suite.l6_view, styles: suite.style_view, dialog: suite.dialog_view, **more))
    end

    def canvases(tree)
      tree.each.select { |c| c.props[:key].to_s.start_with?('l6p_') }.to_h { |c| [c.props[:key].delete_prefix('l6p_'), c.props[:layers]] }
    end

    it 'is behind every part that has a text style, and the others keep the window\'s' do
      suite.style_choices.each { |id, _| (suite.settings['styles'] ||= {})[id] = { 'bg' => navy } }
      drawn = canvases(board)
      styled = suite.style_choices.map(&:first) & drawn.keys
      expect(styled.size).to be > 10
      styled.each { |id| expect(drawn[id].first[:color]).to include(rgb.slice(:r, :g, :b)), id }
      (drawn.keys - styled).each { |id| expect(drawn[id].first[:color]).to eq(suite::BG), id }
    end

    it 'is behind Lich\'s own story window too' do
      suite.settings['styles'] = { 'story' => { 'bg' => navy } }
      stories = board(story_native: true).each.select { |c| c.type.to_s == 'story' }.to_h { |c| [c.props[:key], c.props[:background]] }
      expect(stories['l6n_story']).to include(rgb.slice(:r, :g, :b))
      expect(stories.except('l6n_story').values).to all(eq(suite::BG))
    end

    it 'keeps its color in black and white, and leaves the next part\'s tracks alone' do
      suite.settings['styles'] = { 'creatures' => { 'bg' => '#602010' } }
      drawn = canvases(board(icon_color: 'bw'))
      expect(drawn['creatures'].first[:color]).to include(r: 96, g: 32, b: 16)
      drawn = canvases(board)
      expect(drawn['creatures'].map { |l| l[:color] }).to include(suite.track_for({ r: 96, g: 32, b: 16 }))
      others = drawn.except('creatures').values.flatten.map { |l| l[:color] }
      expect(others).not_to include(suite.track_for({ r: 96, g: 32, b: 16 }))
      expect(Thread.current[:lode_back]).to be_nil
    end

    it 'is picked from the right-click menu, shown at once, and taken back by Cancel or Usual text style' do
      events = Queue.new
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE',
                                        root_props: { bare: true, theme: :dark, size: [1500, 900] })
      suite.render(tb, { window: [1500, 900] }.merge(spec.busy_model(l6: suite.l6_view, styles: {}, dialog: nil)), spec.art, events)
      menu = tb.build.each.find { |c| c.props[:key] == 'l6cm_room' }
      item = menu.children.find { |c| c.props[:key] == 'back' }
      tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == item.cid }.last.call
      suite.dialog_handle(events.pop(true))
      expect(suite.dialog_view.values_at(:part, :target)).to eq(%w[room bg])
      suite.dialog_handle([:dialog, :pick, navy])
      expect(suite.style_view['room']).to eq('bg' => navy)
      expect { board }.not_to raise_error
      suite.dialog_handle([:dialog, :cancel])
      expect(suite.style_view['room'].to_h).to be_empty

      suite.settings['styles'] = { 'room' => { 'bg' => navy } }
      expect(suite.part_resets).to include('room')
      allow(suite).to receive(:msg)
      suite.style_clear('room')
      expect(suite.settings['styles']).to be_nil
    end
  end

  describe 'HANDS in columns' do
    # Every word by column and row, for a part so many columns wide and rows high.
    def placed(cols, rows, feet = 1)
      hands = %w[RIGHT LEFT PREP R1 R2 R3].map { |n| [n, nil, n] }
      things = (1..feet).map { |i| { id: i, name: "thing#{i}" } }
      l = []
      w = cols * suite.wide_px(suite::L6_HAND_W) + 4
      suite.l6_hands(l, nil, { hands: hands, treasure: { feet: things } }, w, rows * suite.row_px + 2)
      place = ->(x, y) { [x > w / 2 ? 1 : 0, (y - 2) / suite.row_px] }
      words = l.select { |e| e[:kind].to_s == 'label' && e[:text] != '-' }
      tips = l.select { |e| e[:kind].to_s == 'region' }
      [words.to_h { |e| [e[:text], place.(e[:x], e[:y])] }, tips.to_h { |e| [e[:label], place.(e[:x1], e[:y1])] }]
    end

    it 'keeps your hands and FEET on the left and the reserve on the right in two' do
      words, tips = placed(2, 4)
      expect(words).to include('RIGHT' => [0, 0], 'LEFT' => [0, 1], 'PREP' => [0, 2], 'FEET' => [0, 3], 'thing1' => [0, 3],
                               'R1' => [1, 0], 'R2' => [1, 1], 'R3' => [1, 2])
      expect(tips).to include('R1' => [1, 0], 'PREP' => [0, 2], 'get thing1' => [0, 3])
      expect(placed(2, 4, 0)[0]['FEET']).to eq([0, 3])
    end

    it 'puts more at your feet under both, and says when some do not fit' do
      expect(placed(2, 5, 4)[0]).to include('thing1' => [0, 3], 'thing2' => [0, 4], 'thing3' => [1, 3], 'thing4' => [1, 4])
      expect(placed(2, 4, 4)[0]).to include('thing1' => [0, 3], '+3 more' => [1, 3])
    end

    it 'goes straight down in one, and as before in two too low for it' do
      expect(placed(1, 7)[0]).to include('R1' => [0, 3], 'R3' => [0, 5], 'FEET' => [0, 6])
      expect(placed(2, 2)[0]).to include('RIGHT' => [0, 0], 'LEFT' => [0, 1], 'PREP' => [1, 0], 'R1' => [1, 1])
    end
  end

  describe 'a font of its own for a part' do
    after { Thread.current[:lode_face] = nil }

    it 'leaves room for its wider capitals, and measures ours as always' do
      usual = suite.text_w('CREATURES', 10, strong: true)
      Thread.current[:lode_face] = suite.face_caps('Georgia')
      expect(suite.text_w('CREATURES', 10, strong: true)).to be > usual * 1.2
      expect(suite.text_w('troll 12', 10)).to eq(48.0)
      expect(suite.face_caps('Some Font')).to eq(suite::FACE_CAPS_OTHER)
      ['', nil, 'Fira Code', 'Consolas', 'DejaVu Sans Mono'].each { |f| expect(suite.face_caps(f)).to be_nil, f.inspect }
    end

    it 'moves what is beside a title, in that part alone' do
      # The caption and what follows it, by part, with and without the font.
      at = lambda do |styles|
        v = suite.l6_view
        tree = LodeSpec.build(LodeSpec.busy_model(l6: v, styles: styles))
        Thread.current[:lode_face].nil? or raise 'left set'
        %w[creatures hands].to_h do |id|
          part = tree.each.find { |c| c.type.to_s == 'composite' && c.props[:layers].to_s.include?(id == 'hands' ? 'steel broadsword' : 'CREATURES') }
          words = part.props[:layers].select { |l| l[:kind].to_s == 'label' }
          [id, words.find { |l| l[:text].to_s.match?(id == 'hands' ? /steel broadsword/ : /\ANAME|\ANOUN/) }[:x]]
        end
      end
      plain = at.({})
      wide = at.({ 'creatures' => { 'font' => 'Georgia' } })
      at.(suite::L6_IDS.to_h { |id| [id, { 'font' => 'Georgia' }] }) # nothing left over from the last part
      expect(wide['creatures']).to be > plain['creatures']
      expect(wide['hands']).to eq(plain['hands'])
    end
  end

  describe 'a Saga file in IMPORT/EXPORT' do
    let(:raw) { LodeSpec.saga_export }
    let(:dir) { Dir.mktmpdir('lode_saga') }

    around do |example|
      was = Marshal.load(Marshal.dump(suite.settings))
      example.run
    ensure
      suite.settings.replace(was)
      suite.instance_variable_set(:@saga_scripts, nil)
      %i[@macro_sets @macro_bindings @story_rules @saga_slow @trigger_rules].each { |v| suite.instance_variable_set(v, nil) }
    end

    before do
      allow(suite).to receive_messages(save_settings: nil, story_repaint: nil, scripts_path: File.join(dir, 'scripts.json'),
                                       window_now: { 'width' => 2000, 'height' => 1000, 'position' => [0, 0] })
      stub_const('Lode::Char', double(name: 'Tester'))
    end

    after { FileUtils.remove_entry(dir) }

    def read(data)
      File.write(File.join(dir, 'saga-settings.json'), JSON.generate(data))
      suite.transfer_read(File.join(dir, 'saga-settings.json'))
    end

    def bring(data, merge: true)
      file = read(data)
      suite.transfer_apply(file, file[:counts].select { |_, (n, _)| n.positive? }.keys, merge: merge)
      file
    end

    def shown(key = suite.settings['design']) = suite.settings[key].select { |_, r| r[4] }

    def style_page
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
      tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, Queue.new, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
      tb.build.each.to_h { |c| [c.props[:key].to_s, c] }
    end

    it 'opens Text style, and SETTINGS, whatever size Saga\'s text was' do
      allow(suite).to receive(:msg)
      (11..24).each do |px|
        bring(LodeSpec.saga_export('streamFontOverrides' => { 'speech' => { 'standard' => { 'size' => px } } }))
        saved = suite.settings['styles'].dig('speech', 'size') || 100
        expect(saved).to eq((px * 100.0 / 12).round)
        suite.dialog_open('style')
        suite.instance_variable_get(:@dialog)[:draft]['part'] = 'speech'
        size = style_page.find { |k, _| k.start_with?('dlg_sty_z_') }.last
        expect(size.props[:value]).to eq((saved / 5.0).round * 5), "#{px} px"
        suite.dialog_close
        expect(suite.settings['styles'].dig('speech', 'size') || 100).to eq(saved) # looked at, not changed
      end
    end

    it 'opens every other box on a number between two of its steps, and Okay changes none of them' do
      allow(suite).to receive_messages(msg: nil, voice_names: [])
      odd = { 'font-scale' => 1.03, 'scale' => 1.02, 'effect-icons' => 20.4, 'story-buffer' => 1234.5, 'reader-volume' => 53, 'silent-check-interval' => 61.5 }
      suite.settings.merge!(odd)
      suite.dialog_open('settings')
      fields = suite.settings_section_fields(suite.dialog_view[:sections]).to_h { |f| [f[:key], f] }
      names = suite.dialog_view[:sections].map { |s| s[:name] }
      names.each do |name|
        suite.instance_variable_get(:@dialog)[:draft]['tab'] = name
        expect { style_page }.not_to raise_error, name
      end
      boxes = odd.keys & fields.keys
      expect(boxes.size).to be >= 4
      shown = boxes.to_h { |k| [k, suite.on_step(odd[k], *fields[k].values_at(:min, :max), fields[k][:step] || 1)] }
      expect(suite.settings_save(shown, fields.values, odd)).to be_empty
      expect(suite.settings).to include(odd)
      suite.dialog_close
      suite.dialog_open('advanced')
      expect { style_page }.not_to raise_error
      suite.dialog_close
    end

    it 'rounds to the steps a number box counts from its least' do
      expect([117, 118, 49, 251, 250].map { |n| suite.on_step(n, 50, 250, 5) }).to eq([115, 120, 50, 250, 250])
      expect(suite.on_step(1.03, 0.75, 3.0, 0.05)).to eq(1.05)
      expect(suite.on_step(1.25, 0, 3600, 0.5)).to eq(1.5)
      expect(suite.on_step(9, 0, 10, 4)).to eq(8)
      expect([Float::NAN, Float::INFINITY].map { |n| suite.on_step(n, 2, 72) }).to eq([2, 2])
    end

    it 'keeps a trigger\'s time between sends that its box can only show rounded' do
      allow(suite).to receive_messages(msg: nil, voice_names: [])
      suite.settings['triggers'] = '/it is time/ => stand => 1.25'
      suite.dialog_open('triggers')
      row = suite.trigger_rows(suite.settings['triggers'].lines).first[1]
      events = Queue.new
      view = suite.dialog_view
      expect(row[:cooldown]).to eq(1.25)
      tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
      view = view.merge(prompt: { kind: 'trigger', item: row, title: 'Edit' })
      tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, events, view, 1.0, 1400, 900, 1400) }
      tree = tb.build.each.to_h { |c| [c.props[:key].to_s, c] }
      box = tree.find { |k, _| k.start_with?('dlg_p_te_') }
      expect(box.last.props[:value]).to eq(1.5)
    ensure
      suite.dialog_close
    end

    it 'brings in every saved layout whose names start the same, and the same ones again' do
      grid = ->(w) { raw['characterSettings']['layout'].merge('gridLayout' => [{ 'i' => 'a', 'x' => 0, 'y' => 0, 'w' => w, 'h' => 90 }, { 'i' => 'b', 'x' => 0, 'y' => 90, 'w' => 200, 'h' => 10 }, { 'i' => 'h', 'x' => w, 'y' => 0, 'w' => 200 - w, 'h' => 90 }]) }
      saved = { 'Hunting two monitors' => grid.(100), 'Hunting two monitor setup' => grid.(120), 'Hunting two monitor other' => grid.(140), 'Town' => grid.(160) }
      file = raw.merge('globals' => raw['globals'].merge('savedLayouts' => saved))
      2.times do
        bring(file)
        names = suite.layout_list.map(&:last).grep(/\ASaga: /).reject { |n| n.include?('drawer') }
        expect(names).to eq(['Saga: Hunting two monito', 'Saga: Hunting two moni 2', 'Saga: Hunting two moni 3', 'Saga: Town'])
        widths = names.map { |n| suite.settings[suite.layout_list.find { |_, x| x == n }.first]['story'][2] }
        expect(widths).to eq(widths.uniq.sort)
      end
    end

    it 'puts back the scripts too when the import fails at the end' do
      suite.scripts_save([{ 'name' => 'mine', 'alias' => 'mine', 'body' => 'put bow' }])
      mine = suite.saga_scripts
      variables = suite.settings['variables']
      cats = { 'scripts' => { 'scripts' => [{ 'name' => 'theirs', 'alias' => 'theirs', 'body' => 'put axe' }], 'variables' => { 'v' => 'x' } } }
      file = { path: 'x.json', kind: 'lode', cats: cats, counts: { 'scripts' => [1, ''] } }
      suite.instance_variable_set(:@dialog, { kind: 'transfer', tab: 0, draft: { 'loaded' => file, 'picks' => ['scripts'], 'merge' => false } })
      allow(suite).to receive_messages(transfer_backup: 'b.json', dialog_close: nil)
      allow(suite).to receive(:save_settings).and_raise(Errno::ENOSPC)
      suite.transfer_ok({})
      expect(suite.instance_variable_get(:@dialog)).to include(error: true, note: a_string_starting_with('Import failed'))
      expect(suite.saga_scripts).to eq(mine)
      expect(JSON.parse(File.read(File.join(dir, 'scripts.json')))).to eq(mine)
      expect(suite.settings['variables']).to eq(variables)
    ensure
      suite.instance_variable_set(:@dialog, nil)
    end

    it 'still has the scripts after a restart when the disk fills while the imported ones are written' do
      suite.scripts_save([{ 'name' => 'mine', 'alias' => 'mine', 'body' => 'put bow' }])
      mine = suite.saga_scripts
      cats = { 'scripts' => { 'scripts' => [{ 'name' => 'theirs', 'alias' => 'theirs', 'body' => 'put axe' }] } }
      file = { path: 'x.json', kind: 'lode', cats: cats, counts: { 'scripts' => [1, ''] } }
      suite.instance_variable_set(:@dialog, { kind: 'transfer', tab: 0, draft: { 'loaded' => file, 'picks' => ['scripts'], 'merge' => false } })
      allow(suite).to receive_messages(transfer_backup: 'b.json', dialog_close: nil)
      # The disk fills half way through the text, whichever way it is written.
      full = 0
      allow(File).to receive(:binwrite).and_wrap_original do |write, to, text, *rest|
        next write.call(to, text, *rest) unless text.include?('theirs')

        write.call(to, text[0, text.size / 2])
        full += 1
        raise Errno::ENOSPC
      end
      allow(Tempfile).to receive(:create).and_wrap_original do |create, *args, &block|
        create.call(*args) do |f|
          allow(f).to receive(:write).and_wrap_original do |write, text|
            write.call(text[0, text.size / 2])
            full += 1
            raise Errno::ENOSPC
          end
          block.call(f)
        end
      end
      suite.transfer_ok({})
      expect(full).to eq(1)
      expect(suite.instance_variable_get(:@dialog)).to include(error: true, note: a_string_starting_with('Import failed'))
      suite.instance_variable_set(:@saga_scripts, nil) # as after a restart: read from disk
      expect(suite.saga_scripts).to eq(mine)
      expect(Dir.children(dir).grep(/scripts/)).to eq(['scripts.json'])
    ensure
      suite.instance_variable_set(:@dialog, nil)
    end

    it 'names two saved layouts apart when the names are cut right after a 2' do
      names = ['Hunting monitors 2 wide', 'Hunting monitors 2 tall', 'Hunting monitors 2 old'].each_with_object([]) { |n, had| had << suite.saga_layout_name(n, had) }
      expect(names).to eq(['Hunting monitors 2', 'Hunting monitors 3', 'Hunting monitors 4'])
    end

    it 'takes no number that is not one, from any part of a LODE or a Saga file' do
      write = lambda do |data|
        path = File.join(dir, 'x.json')
        File.write(path, JSON.generate(data).gsub('"BIG"', '1e999').gsub('"HUGE"', '9' * 400))
        suite.transfer_read(path)[:cats]
      end
      numbers = ->(v) { v.is_a?(Hash) ? v.values.flat_map(&numbers) : (v.is_a?(Array) ? v.flat_map(&numbers) : [v].grep(Numeric)) }
      %w[BIG HUGE].each do |n|
        cats = write.({ 'format' => 'lode-settings', 'categories' => {
                        'styles' => { 'font-scale' => n, 'styles' => { 'story' => { 'size' => n, 'color' => '#102030' } } },
                        'prefs' => { 'scale' => n, 'silent-check-interval' => n, 'my-number' => n, 'map' => { 'zoom' => n, 'dark' => true }, 'links' => true },
                        'layout' => { 'l6' => { 'story' => [0, 0, n, 100, true], 'doll' => [0, 0, 94, 182, true] } },
                        'streams' => { 'windows' => [{ 'id' => 'cs_u0000a', 'name' => 'A', 'rules' => [{ 'src' => 'a', 'n' => n }] }] },
                        'window' => { 'window' => { 'width' => n, 'height' => 900 } }, 'scripts' => { 'variables' => { 'v' => n, 'w' => 'x' } }
                      } })
        expect(numbers.(cats).map(&:to_f)).to all(be_finite), n
        expect(cats['styles']).to eq('styles' => { 'story' => { 'color' => '#102030' } })
        expect(cats['prefs']).to eq('map' => { 'dark' => true }, 'links' => true)
        expect(cats['layout']['l6'].keys).to eq(['doll'])
        expect(cats['scripts']['variables']).to eq('w' => 'x')
        saga = LodeSpec.saga_export('triggers' => [{ 'pattern' => 'a', 'command' => 'b', 'cooldownMs' => n }],
                                    'fontPrefs' => { 'propSize' => n, 'infoSize' => 12, 'propColor' => '#ffeedd' })
        saga['characterSettings']['layout'] = saga['characterSettings']['layout'].merge('gridCols' => n, 'rightPullWidthFrac' => n)
        cats = write.(saga)
        expect(numbers.(cats).map(&:to_f)).to all(be_finite), n
        expect(cats).to include('styles', 'layout', 'triggers')
      end
    end

    it 'opens Saga\'s layout: every panel where it was, in a layout of its own' do
      mine = Marshal.load(Marshal.dump(suite.settings['l6']))
      bring(raw)
      expect(suite.layout_name(suite.settings['design'])).to eq('Saga Tester')
      expect(suite.settings['l6']).to eq(mine)
      at = shown
      expect(at.keys).to contain_exactly('story', 'prompt', 'thoughts', 'speech', 'doll', 'compass', 'bars', 'hands', 'creatures', 'timers')
      wide = at.values.map { |x, _, w, _| x + w }.max
      expect(wide).to eq(1600) # 400 pixels were a quarter of it
      expect(at['story'][0, 3]).to eq([400, 0, 800])
      expect(at['prompt'][0]).to eq(400)
      expect(at['prompt'][1]).to be >= at['story'][1] + at['story'][3]
      # Two tabs of one panel, one above the other, the open one first; a hidden tab stays out.
      expect(at['thoughts'][0]).to eq(1200)
      expect(at['speech'][1]).to eq(at['thoughts'][1] + at['thoughts'][3])
      # Down over the panel LODE has nothing for.
      expect(at['speech'][1] + at['speech'][3]).to eq(at['prompt'][1] + at['prompt'][3])
    end

    it 'lays no part over another, though the pieces of a Saga panel may' do
      bring(raw)
      at = shown.to_a
      at.combination(2) do |(a, (ax, ay, aw, ah)), (b, (bx, by, bw, bh))|
        clear = ax + aw <= bx + 1 || bx + bw <= ax + 1 || ay + ah <= by + 1 || by + bh <= ay + 1
        expect(clear).to be(true), "#{a} and #{b}"
      end
    end

    it 'cuts a part that laps a little over the next, and only then' do
      expect(suite.saga_apart({ 'a' => [0, 0, 100, 110], 'b' => [0, 100, 100, 100], 'c' => [95, 0, 50, 90] }))
        .to eq('a' => [0, 0, 95, 100], 'b' => [0, 100, 100, 100], 'c' => [95, 0, 50, 90])
      over = { 'a' => [0, 0, 100, 100], 'b' => [20, 20, 20, 20] }
      expect(suite.saga_apart(over.dup)).to eq(over)
    end

    it 'builds as a page, both layouts' do
      bring(raw)
      suite.layout_list.each do |key, _|
        suite.settings['design'] = key
        expect { LodeSpec.build(LodeSpec.busy_model(l6: suite.l6_view, design: key, styles: suite.settings['styles'])) }.not_to raise_error
      end
    end

    it 'makes a side drawer a layout its key opens and closes' do
      bring(raw)
      main = suite.settings['design']
      suite.drawer_toggle('right')
      open = shown
      expect(suite.settings['design']).not_to eq(main)
      expect(open).to include('calendar', 'story')
      expect(open['calendar'][0]).to eq(960) # the right 0.4 of it
      expect(open['calendar'][3]).to eq(open['prompt'][1] + open['prompt'][3]) # all of its height
      expect(open['story'][0] + open['story'][2]).to be <= 960
      expect(open).not_to include('thoughts')
      suite.drawer_toggle('right')
      expect(suite.settings['design']).to eq(main)
      suite.drawer_toggle('left')
      expect(suite.settings['design']).to eq(main)
      expect(suite.take_macro_note).to eq('This layout has no left drawer')
    end

    it 'brings fonts, sizes and colors, each part\'s own over the usual' do
      bring(raw)
      st = suite.settings['styles']
      expect(st['story']).to eq('font' => 'Georgia', 'fixed' => 'Consolas', 'size' => 150)
      expect(suite.saga['text']).to eq('#ffeedd')
      expect(st['speech']).to include('font' => 'Georgia', 'size' => 200, 'color' => '#00ff00')
      expect(st['creatures']).to eq('font' => 'Verdana', 'color' => '#aabbcc')
      expect(st['bars']).to eq('color' => '#aabbcc') # its words need letters of one width
      expect(st['thoughts']['bg']).to eq('#102030')
      expect(suite.settings['background']).to eq('#0a0b0c')
    end

    it 'sets the switches both have' do
      bring(raw)
      expect(suite.settings.slice('links', 'story-prompt', 'reconnect', 'timers-hide'))
        .to eq('links' => false, 'story-prompt' => false, 'reconnect' => false, 'timers-hide' => 'buffs')
    end

    it 'says what has no place here' do
      file = read(raw)
      expect(file[:notes].join("\n")).to include('Not shown in LODE: Moon phases.', '2 aliases stay in Saga', 'does not save its window')
    end

    it 'replaces its own layout when brought in again, not yours' do
      suite.settings['layouts'] = [{ 'key' => 'custom5', 'name' => 'Mine' }]
      suite.settings['custom5'] = { 'story' => [1, 2, 300, 400, true] }
      allow(suite).to receive(:l6_ids).and_return(suite.l6_ids + ['cs_mine'])
      2.times { bring(raw) }
      expect(suite.settings[suite.settings['design']]['cs_mine'][4]).to be(false) # a stream of yours starts hidden there
      expect(suite.layout_list.map(&:last)).to eq(['Mine', 'Saga Tester', 'Saga Tester, right drawer'])
      expect(suite.settings['custom5']).to eq('story' => [1, 2, 300, 400, true])
      bring(raw, merge: false)
      expect(suite.layout_list.map(&:last)).to include('Mine')
    end

    it 'leaves alone what the file was saved without' do
      suite.settings['saga'] = { 'highlights' => [{ 'src' => 'x', 'flags' => '', 'scope' => 'match' }] }
      bring(raw, merge: false)
      expect(suite.saga['highlights'].size).to eq(1)
    end

    it 'brings scripts and variables, and an export takes them along' do
      bring(raw)
      expect(suite.saga_scripts.map { |s| s['alias'] }).to eq(['greet'])
      expect(suite.script_vars).to eq('sack' => 'green sack')
      out = File.join(dir, 'out.json')
      suite.transfer_export(out, ['scripts'])
      expect(suite.transfer_read(out)[:counts]['scripts']).to eq([2, '1 script, 1 variable'])
    end

    it 'takes no more scripts than a backup or an export can bring back' do
      stub_const("#{suite}::TRANSFER_MAX_BYTES", 60_000)
      stub_const("#{suite}::SCRIPT_STORE_MAX", 36_000)
      lot = ->(who) { { kind: 'lode', path: 'x.json', cats: { 'scripts' => { 'scripts' => Array.new(5) { |i| { 'name' => "#{who}#{i}", 'alias' => "#{who}#{i}", 'body' => "x#{"\n" * 2500}" } } } } } }
      suite.transfer_apply(lot.call('a'), ['scripts'], merge: true)
      expect(suite.saga_scripts.size).to eq(5)
      expect { suite.transfer_apply(lot.call('b'), ['scripts'], merge: true) }.to raise_error(/scripts.*too big/)
      expect(suite.saga_scripts.map { |x| x['name'] }).to eq(%w[a0 a1 a2 a3 a4])
      out = File.join(dir, 'all.json')
      suite.transfer_export(out, suite::TRANSFER_CATS.map(&:first))
      expect(suite.transfer_read(out)[:cats]['scripts']['scripts'].size).to eq(5)
      expect(suite::SCRIPT_STORE_MAX).to be < suite::TRANSFER_MAX_BYTES
    end

    it 'takes the rest of a file whose layout makes no sense' do
      l = raw['characterSettings']['layout']
      [[], { 'gridLayout' => 7 }, { 'gridLayout' => [nil, 3, { 'i' => 'a', 'x' => 'q' }] }, l.merge('panels' => []),
       l.merge('gridCols' => 'x', 'gridLayout' => l['gridLayout'].map { |g| g.merge('w' => 0) }),
       l.merge('gridLayout' => [{ 'i' => 'a', 'x' => 1e300, 'y' => 0, 'w' => 1, 'h' => 1 }])].each do |bad|
        file = read(LodeSpec.saga_export('layout' => bad))
        expect(file[:cats]).to include('scripts'), bad.inspect
        expect(file[:cats]).not_to include('layout'), bad.inspect
      end
      bad = { 'customPanels' => { 'canvas:1' => { 'widgets' => [1, { 'widgetId' => nil }] } }, 'permanentPopups' => [], 'displayPrefs' => 3,
              'fontPrefs' => { 'propSize' => 'big', 'propColor' => 4 }, 'streamFontOverrides' => [], 'scripts' => [3, { 'body' => 4 }], 'scriptVariables' => [] }
      expect(read(LodeSpec.saga_export(**bad).merge('globals' => { 'display' => 3, 'savedLayouts' => { 'x' => 3 } }))[:cats]).to include('layout')
      expect(read(raw.merge('globals' => 3))[:cats]).to include('layout')
    end

    it 'warns of every key and trigger that sends Lich a command' do
      sends = [',e exit', ';lich5-update --add-gem=someone/pkg', 'look\r;repository download thing', '%go now']
      safe = ['say hi; then bow', 'look']
      file = read(LodeSpec.saga_export('triggers' => (sends + safe).map { |c| { 'pattern' => 'a', 'command' => c } }, 'scriptVariables' => { 'go' => ';thing' }))
      expect(file[:notes].join).to include('4 triggers in it can send commands to Lich')
      expect(read(raw)[:notes].join).not_to include('commands to Lich')
      macros = "F1 => ;go2 bank\nF2 => \\x;e exit\nF3 ~> ;e @\nF4 => look\n# F5 => ;e exit"
      expect(suite.transfer_warnings('macros' => { 'macros' => macros }).join).to include('3 macros in it can send')
      # A script in the file could empty the variable.
      hidden = "F1 => %a%;e exit\nF2 => look\\r%a%%b;go2 bank\nF3 => say %a, hello"
      expect(suite.transfer_warnings('macros' => { 'macros' => hidden }, 'scripts' => { 'variables' => { 'a' => 'hi', 'b' => 'yo' } }).join).to include('2 macros in it can send')
    end

    describe 'whatever a script does to the file\'s variables' do
      let(:out) { [] }
      let(:ruby) { ';e echo 1' }

      before do
        log = out
        suite.define_singleton_method(:do_client) { |command| log << command }
        suite.settings['variables'] = {}
        allow(suite).to receive(:sleep)
      end

      after { suite.singleton_class.send(:remove_method, :do_client) }

      def cats(kind, command, vars = {})
        { 'trigger' => { 'triggers' => { 'triggers' => "/^zz$/ => #{command}" } }, 'macro' => { 'macros' => { 'macros' => "F9 => #{command}" } },
          'hotbar button' => { 'prefs' => { 'hot-own' => { 'hot_n1' => { 'command' => command } } } } }[kind].merge('scripts' => { 'variables' => vars })
      end

      def sends(kind, command, vars)
        out.clear
        suite.settings['variables'] = vars
        suite.instance_variable_set(:@trigger_budget, 9)
        ran = kind == 'trigger' ? suite.trigger_send(command, /zz/.match('zz')) : suite.macro_run(command, true)
        ran.join(3) if ran.is_a?(Thread)
        suite.settings['variables'] = {}
        out.any? { |line| line.match?(/\A(?:<c>)?[;,]./) }
      end

      # The command, the file's variables, and what a script made of them by then.
      [['say 100%\r%b%', { 'b' => ';e echo 1' }, {}], ['%x\r%b%', { 'b' => ';e echo 1' }, {}],
       ['%a%%b%', { 'a' => 'say ', 'b' => ';e echo 1' }, { 'a' => '' }], ['%a%%b%', { 'b' => ';e echo 1' }, { 'a' => '' }],
       ['%a%%b%', { 'a' => 'say ', 'b' => ';e echo 1' }, { 'a' => '<c>' }], ['%a.b%', { 'a.b' => 'say hi', 'a' => ';e echo 1' }, { 'a.b' => nil }],
       ['<%c%;look', {}, { 'c' => 'c>' }], ['%a%c%b%;look', {}, { 'a' => '<', 'b' => '>' }], ['%;b%;look', {}, { ';b' => '' }]].each do |command, vars, change|
        it "counts #{command} with #{vars} (#{change})" do
          ['trigger', 'macro', 'hotbar button'].each do |kind|
            expect(sends(kind, command, vars.merge(change).compact)).to be(true), kind
            expect(suite.transfer_warnings(cats(kind, command, vars)).join("\n")).to include("1 #{kind} in it can send commands to Lich"), kind
          end
        end
      end

      it 'counts what is cleared, left in the command line, or waits for a target or an answer' do
        count = ->(line) { suite.transfer_warnings('macros' => { 'macros' => line }).size }
        ['F9 => say \x;go2 bank', 'F9 ~> ;go2 @', 'F9 => \a;go2 bank', 'F9 => say \\\\ar;go2 bank', 'F9 => %\a%;go2 bank', 'F9 => \?;go2 bank',
         'F9 ~> %a% bank', 'F9 ~> set%a% go ;go2 bank', 'F9 ~> setvariable go ;go2 bank'].each { |line| expect(count.call(line)).to eq(1), line }
        ['F9 => ;go2 bank\xlook', 'F9 => say hi\p;)', 'F9 ~> put @ in my %sack%', 'F9 => put \a in %sack%'].each { |line| expect(count.call(line)).to eq(0), line }
      end

      it 'counts a command that reads a variable of yours which starts one' do
        suite.settings['variables'] = { 'log' => ';log' }
        ['say 100%\r%log%', '%log.x% on', '<c>%log'].each { |c| expect(suite.transfer_warnings(cats('trigger', c))).to match([/\A1 trigger in it can send/]), c }
        expect(suite.transfer_warnings(cats('macro', '%\?% on'))).to match([/\A1 macro in it can send/]) # any of yours could be the answer
        expect(suite.transfer_warnings(cats('trigger', 'say %log%'))).to be_empty
      end

      it 'warns of a variable that starts one by itself: a command of yours may read it' do
        [';e echo 1', ' ,x', '<c>;x', 'c>;x', '%a%;x'].each do |value|
          notes = suite.transfer_warnings('scripts' => { 'variables' => { 'go' => value, 'sack' => 'green sack, or so' } })
          expect(notes).to match([/\A1 variable in it can start a Lich command .* yours too/]), value
        end
        expect(suite.transfer_warnings('scripts' => { 'variables' => { 'go' => 'north; then' } })).to be_empty
      end

      it 'warns of scripts, and of what they are started with, when SETTINGS lets scripts send Lich commands' do
        file = { 'scripts' => { 'scripts' => [{ 'name' => 'x', 'alias' => 'x', 'body' => 'put ;go2 bank' }] } }
        expect(suite.transfer_warnings(file)).to be_empty
        expect(suite.transfer_warnings(cats('trigger', '.go ;go2 bank'))).to be_empty
        suite.settings['script-lich'] = true
        expect(suite.transfer_warnings(file)).to match([/\ASaga scripts may send Lich commands here .* it has 1 script:/])
        ['.go ;go2 bank', '%a%.go x,y', '%a%x ;go2 bank'].each { |c| expect(suite.transfer_warnings(cats('trigger', c)).size).to eq(1), c }
        expect(suite.transfer_warnings(cats('trigger', '.go bank'))).to be_empty
      end

      it 'says when a variable hands a trigger the line\'s own words' do
        notes = suite.transfer_warnings(cats('trigger', '%cap%', 'cap' => '$2'))
        expect(notes).to match([/\A1 trigger in it lets the line .* pick the command/, /\A1 variable in it stands for what a trigger caught/])
        script = { 'scripts' => { 'scripts' => [{ 'name' => 'x', 'alias' => 'x', 'body' => 'setvariable cap $2' }] } }
        expect(suite.transfer_warnings(cats('trigger', '%cap%').merge(script))).to match([/\A1 trigger in it lets/])
        expect(suite.transfer_warnings(cats('trigger', 'say %cap%').merge(script))).to be_empty
        expect(suite.transfer_warnings(cats('trigger', '%a$1'))).to match([/\A1 trigger in it lets/])
      end
    end

    it 'says which triggers let the game\'s line pick the command' do
      note = ->(list) { suite.transfer_warnings('triggers' => { 'triggers' => list.map { |c| "/(\\w+) (?<t>x)/ => #{c}" }.join("\n") }).join }
      expect(note.call(['$1', 'look\r$<t>', '%a% $1', 'nod\p<c>$1'])).to include('4 triggers in it').and include('pick the command')
      expect(note.call(['say $1', '$$1', '$$$1', 'look', 'nod\rwhisper $1 hi'])).to eq('')
    end

    describe 'with hotbar buttons and quick links of your own' do
      let(:mine) do
        { 'hot-own'             => { 'hot_n1' => { 'text' => 'Bow', 'command' => 'bow\rsmile' }, 'hot_kill' => { 'command' => 'attack' } },
          'hot-magic-own'       => { 'hot_m1' => { 'command' => 'incant 101' } },
          'quick-own'           => [{ 'text' => 'Bank', 'command' => 'look bank' }],
          'hot-keys'            => { 'Alt+Q' => 'hot_n1' },
          'hot-order'           => %w[hot_n1 hot_kill], 'hot-hidden' => %w[hot_skin], 'hot-favorites' => %w[hot_n1],
          'hot-favorites-order' => %w[hot_m1 hot_n1] }
      end
      let(:all) { suite.transfer_button_keys }

      def file_of(settings)
        all.each { |k| suite.settings.delete(k) }
        suite.settings.merge!(settings)
        suite.transfer_export(File.join(dir, 'b.json'), ['prefs'], replace: true)
        all.each { |k| suite.settings.delete(k) }
        suite.transfer_read(File.join(dir, 'b.json'))
      end

      def now = suite.settings.slice(*all).compact

      it 'brings them back from a file and from a backup' do
        [false, true].each do |merge|
          file = file_of(mine)
          expect(file[:counts]['prefs'][1]).to eq('3 buttons, 1 quick link')
          suite.transfer_apply(file, ['prefs'], merge: merge)
          expect(now).to eq(merge ? mine.except('hot-hidden') : mine)
        end
        allow(suite).to receive(:transfer_dir).and_return(File.join(dir, 'backups'))
        suite.settings.merge!(mine)
        backup = suite.transfer_backup
        suite.settings['hot-own'] = { 'hot_n1' => { 'command' => 'other' } }
        suite.settings['hot-magic-hidden'] = %w[hot_m1]
        suite.transfer_apply(suite.transfer_read(backup), ['prefs'], merge: false)
        expect(now).to eq(mine) # what came later is gone
      end

      it 'keeps yours with Keep and merge, the file\'s beside them, its key and place following' do
        file = file_of(mine)
        suite.settings.merge!('hot-own' => { 'hot_n1' => { 'command' => 'wave' }, 'hot_kill' => { 'command' => 'ambush' } },
                              'hot-keys' => { 'Alt+Q' => 'hot_n1', 'Alt+W' => 'hot_kill' },
                              'quick-own' => [{ 'text' => 'Home', 'command' => 'go home' }, { 'text' => 'bank', 'command' => 'old' }])
        2.times do # the same file again adds nothing
          suite.transfer_apply(file, ['prefs'], merge: true)
          expect(suite.settings['hot-own']).to eq('hot_n1' => { 'command' => 'wave' }, 'hot_kill' => { 'command' => 'attack' },
                                                  'hot_n2' => { 'text' => 'Bow', 'command' => 'bow\rsmile' })
          expect(suite.settings['hot-keys']).to eq('Alt+W' => 'hot_kill', 'Alt+Q' => 'hot_n2')
          expect(suite.settings['hot-favorites']).to eq(%w[hot_n2])
          expect(suite.settings['quick-own']).to eq([{ 'text' => 'Home', 'command' => 'go home' }, { 'text' => 'Bank', 'command' => 'look bank' }])
          expect(suite.settings['hot-hidden']).to be_nil
        end
        # A file from before this has none, and changes none.
        expect(suite).not_to receive(:transfer_buttons_add)
        [true, false].each { |merge| suite.transfer_apply({ kind: 'lode', cats: { 'prefs' => { 'links' => true } } }, ['prefs'], merge: merge) }
        expect(suite.settings['hot-own'].size).to eq(3)
      end

      it 'takes no more buttons than a bar holds, and says so' do
        lots = (1..39).to_h { |i| ["hot_n#{i}", { 'command' => "say #{i}" }] }
        file = file_of(mine.merge('hot-own' => { 'hot_n1' => { 'command' => 'bow' }, 'hot_n2' => { 'command' => 'nod' } }, 'hot-keys' => { 'Alt+Q' => 'hot_n2' }))
        suite.settings['hot-own'] = lots
        expect(suite).to receive(:msg).with(/1 .*did not fit/)
        suite.transfer_apply(file, ['prefs'], merge: true)
        expect(suite.settings['hot-own']).to eq(lots.merge('hot_n40' => { 'command' => 'bow' }))
        expect(suite.settings['hot-keys']).to be_nil
      end

      it 'gives a key or a place only to a button the file holds, or a usual one' do
        suite.settings.merge!('hot-own' => { 'hot_n1' => { 'command' => 'smile' } }, 'hot-keys' => { 'Alt+W' => 'hot_n1' })
        file = { kind: 'lode', cats: { 'prefs' => { 'hot-keys' => { 'Alt+Q' => 'hot_n1', 'Alt+E' => 'hot_kill' }, 'hot-favorites' => %w[hot_n1 hot_loot] } } }
        suite.transfer_apply(file, ['prefs'], merge: true)
        expect(suite.settings['hot-keys']).to eq('Alt+W' => 'hot_n1', 'Alt+E' => 'hot_kill')
        expect(suite.settings['hot-favorites']).to eq(%w[hot_loot])
      end

      it 'says when a key it brings is one your macros use' do
        suite.settings.merge!('macros' => "F9 => wave\nF8 => bow", 'macros-on' => true, 'hot-keys' => { 'F8' => 'hot_loot' })
        file = { kind: 'lode', cats: { 'prefs' => { 'hot-keys' => { 'F9' => 'hot_kill', 'F8' => 'hot_loot', 'Alt+E' => 'hot_room' } } } }
        [true, false].each do |merge|
          suite.settings['hot-keys'] = { 'F8' => 'hot_loot' }
          expect(suite).to receive(:msg).once.with(/\AThe macro on F9 waits while a hotbar shows/)
          suite.transfer_apply(file, ['prefs'], merge: merge)
        end
        expect(suite).not_to receive(:msg)
        suite.transfer_apply(file, ['prefs'], merge: true) # nothing new
        suite.settings.merge!('macros-on' => false, 'hot-keys' => nil)
        suite.transfer_apply(file, ['prefs'], merge: true)
      end

      it 'moves your button to the file\'s key for it, and leaves out a link that does not fit' do
        suite.settings.merge!('hot-keys' => { 'Alt+W' => 'hot_kill' },
                              'quick-own' => (1..suite::QUICK_OWN_MAX).map { |i| { 'text' => "l#{i}", 'command' => 'look' } })
        file = { kind: 'lode', cats: { 'prefs' => { 'hot-keys' => { 'Alt+E' => 'hot_kill' }, 'quick-own' => [{ 'text' => 'new', 'command' => 'bow' }] } } }
        suite.instance_variable_set(:@hot_moving, { region: 'hot_kill' })
        expect(suite).to receive(:msg).once.with(/\A1 .*did not fit/)
        suite.transfer_apply(file, ['prefs'], merge: true)
        expect(suite.settings['hot-keys']).to eq('Alt+E' => 'hot_kill')
        expect(suite.settings['quick-own'].size).to eq(suite::QUICK_OWN_MAX)
        expect(suite.instance_variable_get(:@hot_moving)).to be_nil
      end

      it 'says that Clear and overwrite takes yours away, when the file would' do
        page = Class.new(BasicObject) do
          def initialize(seen) = @seen = seen
          def proc(&block) = block
          def method_missing(_name, *_args, content: nil, **_opts, &block)
            @seen << content if content
            block && instance_exec(&block)
          end
          def respond_to_missing?(*) = true
        end
        said = lambda do |file, merge|
          seen = []
          dr = { 'files' => [], 'file' => file[:path], 'loaded' => file, 'picks' => ['prefs'], 'merge' => merge, 'k' => 0, 'out' => [], 'here' => {} }
          suite.dialog_import(page.new(seen), [], { tx: suite.transfer_view(dr), rev: 1 }, {})
          seen.grep(/^Each list|^Lists merge/).join
        end
        file = file_of('toasts' => false)
        expect(said.call(file, false)).to include('your own hotbar buttons, their keys and your quick links go too')
        expect(said.call(file, true)).not_to include('go too')
        old = file.merge(cats: { 'prefs' => { 'toasts' => false } })
        expect(said.call(old, false)).to include('yours go').and(satisfy { |s| !s.include?('hotbar') })
      end

      it 'counts no preference the file says it has none of' do
        expect(suite.transfer_count('prefs', 'links' => true, 'hot-own' => nil, 'hot-keys' => nil)).to eq([1, nil])
      end

      it 'keeps two buttons alike apart, however often they come in, and no list past its limit' do
        twins = { 'hot-own' => { 'hot_n1' => { 'command' => 'bow' }, 'hot_n2' => { 'command' => 'bow' } }, 'hot-keys' => { 'Alt+Q' => 'hot_n1', 'Alt+W' => 'hot_n2' } }
        file = file_of(twins)
        2.times do
          suite.transfer_apply(file, ['prefs'], merge: true)
          expect(suite.settings.slice('hot-own', 'hot-keys')).to eq(twins)
        end
        stub_const("#{suite}::TRANSFER_REGIONS", 2)
        suite.settings.merge!('hot-order' => %w[hot_kill hot_loot], 'hot-favorites-order' => %w[hot_kill hot_loot])
        suite.transfer_buttons_add('hot-order' => %w[hot_skin], 'hot-favorites-order' => %w[hot_skin])
        expect(suite.settings.values_at('hot-order', 'hot-favorites-order')).to eq([%w[hot_kill hot_loot]] * 2)
      end

      it 'leaves out what is no button, link or key' do
        clean = ->(key, v) { suite.transfer_clean('prefs', key => v)[key] }
        all.each { |k| ['x', 3, true].each { |v| expect(suite.transfer_clean('prefs', k => v)).to be_empty, "#{k} #{v}" } }
        expect(clean.call('hot-own', 'hot_n1' => { 'text' => 'x' * 99, 'command' => "a\n;b#{'c' * 900}", 'icon' => '../../x', 'more' => 1 },
                                     'hot_x' => { 'command' => 'a' }, 'hot_n2' => 'a', 'hot_n3' => { 'command' => ['a'] }, 'hot_m1' => { 'command' => 'a' }))
          .to eq('hot_n1' => { 'text' => 'x' * suite::HOT_OWN_TEXT, 'command' => "a ;b#{'c' * 900}"[0, suite::HOT_OWN_COMMAND] })
        expect(clean.call('hot-own', (1..99).to_h { |i| ["hot_n#{i}", { 'command' => 'a' }] }).size).to eq(suite::HOT_NEW_MAX['hotbar'])
        expect(clean.call('hot-own', (1..9999).to_h { |i| ["hot_pc_x#{i}", { 'command' => 'a' }] }).size).to be <= 500
        expect(clean.call('quick-own', [3, { 'text' => 'a' }, { 'text' => { 'a' => 1 }, 'command' => 'b' }] + [{ 'text' => 'a', 'command' => 'b' }] * 50).size).to be <= suite::QUICK_OWN_MAX
        expect(clean.call('hot-keys', 'Alt+Q' => 'hot_n1', 'Alt+W' => 'hot_n1', 'Enter' => 'hot_kill', 'Alt+E' => 'rm', 'Alt+R' => ['hot_kill'])).to eq('Alt+Q' => 'hot_n1')
        expect(clean.call('hot-order', ['hot_n1', 'hot_n1', 3, 'x', 'hot_m1'])).to eq(%w[hot_n1])
      end

      it 'warns of each that can send Lich a command' do
        file = file_of(mine)
        expect(file[:notes]).to be_empty
        file = file_of('hot-own' => { 'hot_n1' => { 'command' => ';go2 bank' }, 'hot_n2' => { 'command' => 'look\r;go2 bank' }, 'hot_n3' => { 'command' => '%a%;go2 bank' },
                                      'hot_n4' => { 'command' => 'say hi; you' } },
                       'hot-magic-own' => { 'hot_m1' => { 'command' => '\x,go2 bank' } }, 'quick-own' => [{ 'text' => 'a', 'command' => ';go2 bank' }])
        expect(file[:notes].join("\n")).to include('4 hotbar buttons in it can send').and include('1 quick link in it can send')
      end
    end

    it 'warns of a Wrayth file\'s keys too, beside its other notes' do
      notes = lambda do |action|
        f = File.join(dir, 'w.xml')
        File.binwrite(f, %(<settings client="Wrayth"><macros><keys id="0"><k key="F1" action="#{action}\\r"/><k key="F2" action="{ScrollPage}"/></keys></macros></settings>))
        file = suite.transfer_read(f)
        expect(file[:cats]['macros']['macros']).to include(action)
        file[:notes]
      end
      plain = notes.call('look')
      expect(plain.grep(/commands to Lich/)).to be_empty
      got = notes.call(';go2 bank')
      expect(got.grep(/\A1 macro in it can send commands to Lich/).size).to eq(1)
      expect(plain).not_to be_empty
      expect(plain - got).to be_empty
    end

    it 'never lets a file allow its scripts to send Lich commands' do
      expect(suite.transfer_keys('prefs', 'script-lich' => true)).to be_empty
      expect(suite.transfer_clean('prefs', 'script-lich' => true)).to be_empty
      expect(suite.transfer_clean('scripts', 'script-lich' => true)).to be_empty
    end
  end

  describe 'scripts and variables from Saga' do
    let(:sent) { Queue.new }
    let(:told) { Queue.new }
    let(:hooks) { {} }

    around do |example|
      was = Marshal.load(Marshal.dump(suite.settings))
      example.run
    ensure
      suite.script_stop(quiet: true)
      suite.settings.replace(was)
      suite.instance_variable_set(:@saga_scripts, nil)
    end

    before do
      log = sent
      list = hooks
      suite::ScriptRun.define_method(:do_client) { |command| log << command }
      suite.define_singleton_method(:do_client) { |command| log << command }
      stub_const('DownstreamHook', Module.new do
        define_singleton_method(:add) { |name, action| list[name] = action }
        define_singleton_method(:remove) { |name| list.delete(name) }
      end)
      allow(suite).to receive_messages(save_settings: nil, script_roundtime: 0.0)
      allow(suite).to receive(:msg) { |t| log && told << t }
      suite.settings['variables'] = { 'sack' => 'green sack', 'a' => 'apple' }
    end

    after do
      suite::ScriptRun.send(:remove_method, :do_client)
      suite.singleton_class.send(:remove_method, :do_client)
    end

    def game(text) = hooks.values.each { |h| h.call(text) }

    def scripts(**bodies) = suite.instance_variable_set(:@saga_scripts, bodies.map { |n, b| { 'name' => n.to_s, 'alias' => n.to_s, 'body' => b } })

    def start(line, **bodies)
      scripts(**bodies)
      suite.script_command(line)
    end

    # The next command sent, or nil.
    def out = sent.pop(timeout: 3)

    def ended
      sleep 0.01 until (@tries = @tries.to_i + 1) > 300 || !suite.script_running?
      !suite.script_running?
    end

    it 'fills in %variables% and leaves other percent signs' do
      expect(suite.vars_expand('look in my %sack')).to eq('look in my green sack')
      expect(suite.vars_expand('put %a% in %sack%.')).to eq('put apple in green sack.')
      expect(suite.vars_expand('say 100% sure, %nothing%')).to eq('say 100% sure, %nothing%')
    end

    it 'keeps setvariable and deletevariable typed here' do
      expect(suite.script_command('setvariable foe big troll')).to be_nil
      expect(suite.script_vars['foe']).to eq('big troll')
      suite.script_command('deletevariable foe')
      expect(suite.script_vars).not_to have_key('foe')
      expect(suite.script_command('look %a')).to eq('look apple')
    end

    it 'sends a line that names no script to the game' do
      scripts(greet: 'put bow')
      expect(suite.script_command('.other')).to eq('.other')
      expect(suite.script_command('greet')).to eq('greet')
      expect(suite.script_running?).to be(false)
    end

    it 'runs a script with what was typed after its name' do
      start('.greet troll "old man"', greet: "# a note\nput bow %1\nput wave %2\nif_3 put never\nshift\nput nod %1 %%\nhighlight\nput late")
      expect([out, out, out]).to eq(['bow troll', 'wave old man', 'nod old man %'])
      expect(told.pop(timeout: 3)).to include('started')
      expect(told.pop(timeout: 3)).to include('line 7', 'highlight is not a script command')
      expect(ended).to be(true)
      expect(hooks).to be_empty
    end

    it 'waits for the game, and goes where a match says' do
      body = "again:\nmatch again roundtime\nmatchre done /You (\\w+) it/i got\nput get gem\nmatchwait\nput never\ndone:\nput ok %got\nwaitfor All done\nput bye\nexit\nput never"
      start('.loot', loot: body)
      expect(out).to eq('get gem')
      game("...wait 1 second roundtime\n")
      expect(out).to eq('get gem')
      game("<b>You grab it</b>\n")
      expect(out).to eq('ok grab')
      game("all done here\n")
      expect(sent.pop(timeout: 0.2)).to be_nil
      game("<prompt time='1'>&gt;</prompt>\n")
      expect(out).to eq('bye')
      expect(ended).to be(true)
      expect(sent).to be_empty
    end

    it 'moves room by room, and counts' do
      start('.go', go: "counter set 5\ncounter add\ncounter multiply 2\nmove north\nput at %c")
      expect(out).to eq('north')
      game("a line\n<prompt time='1'>&gt;</prompt>\n")
      expect(sent.pop(timeout: 0.2)).to be_nil
      game("<nav rm='12'/>\n")
      expect(out).to eq('at 12')
      start('.next', next: "put west\nnextroom\nput there")
      expect(out).to eq('west')
      sleep 0.1
      game("<nav rm='13'/>\n")
      expect(out).to eq('there')
    end

    it 'never sends Ruby to Lich, however it is written' do
      [';e exit', ',e exit', '; exec exit', '<c>;eq exit', ';execname x exit', ';alias add q=;e exit', ';alias add q = , e exit',
       ';alias add zz=;\?', ',ali add zz=look', ';force alias add zz=;\?', ';alias.lic add zz=;\?'].each do |bad|
        start('.bad', bad: "put #{bad}\nput after")
        expect(ended).to be(true), bad
        expect(sent).to be_empty, bad
      end
      suite.settings['variables'] = { 'x' => "look\n;e exit" }
      start('.bad', bad: 'put %x')
      expect(out).to eq('look ;e exit') # one line of the game's, no command of Lich's
      expect(suite.vars_clean('x' => "look\n;e exit")).to eq('x' => 'look ;e exit')
    end

    it 'sends no Lich command at all until SETTINGS allows them' do
      lines = [';go2 bank', ',go2 bank', '<c>;go2 bank', ';lich5-update --add-gem=someone/pkg', ';l5u --update-gem=someone/pkg', ';repository download thing', ';thing']
      lines.each do |line|
        start('.no', no: "put #{line}\nput after")
        expect(ended).to be(true), line
        expect(sent).to be_empty, line
      end
      start('.no', no: 'move ;go2 bank')
      expect(ended).to be(true)
      start('.no', no: "setvariable x ;go2 bank\nput after")
      expect(ended).to be(true)
      expect(sent).to be_empty
      expect(suite.script_vars).not_to have_key('x') # else the next key with %x in it would send it
      expect(Array.new(told.size) { told.pop }.join).to include('SETTINGS, Command line')
      suite.settings['script-lich'] = true
      start('.fine', fine: "put ;go2 bank\nput ;e exit")
      expect(out).to eq(';go2 bank')
      expect(ended).to be(true)
      expect(sent).to be_empty
    end

    it 'says the same of a Lich command kept in a variable, whatever SETTINGS allows' do
      [false, true].each do |on|
        suite.settings['script-lich'] = on
        told.clear
        start('.no', no: 'setvariable x ;go2 bank')
        expect(ended).to be(true)
        said = Array.new(told.size) { told.pop }.join
        expect(said).to include('may not keep the start of a Lich command in a variable')
        expect(said).not_to include('SETTINGS')
      end
    end

    describe 'started by a trigger with text it caught, Lich commands allowed' do
      before { suite.settings['script-lich'] = true }

      # What the script sends first, given what someone whispered.
      def heard(said, body, trigger: '.run $1')
        @tries = 0
        scripts(run: body, other: 'put other ran', next: 'put %1')
        suite.instance_variable_set(:@trigger_budget, 9)
        suite.trigger_send(trigger, /"(.*)"\z/.match(%(whispers, "#{said}")))
        out
      end

      [['put %0', ';x y'], ['put %1 %2', ';x y'], ['put %2 %3', 'hello ;x y'], ['put %1', '_;x_y'], ['put %1', '";x y"'], ['put %1%2', '<c> ;x y'],
       ["save %0\nput %s", '";x y"'], ["setvariable v %1\nput %v", '";x y"'], ['put .next %0', '_;x_y'], ['%0', 'put ;x y'], ['if_1 move %0', ';x y']].each do |body, said|
        it "starts none (#{body.inspect}, #{said})" do
          expect(heard(said, body)).to match(/\A(?:x|<c>2|x y)/)
          expect(sent.size.zero? || sent.pop !~ /\A(?:<c>)?[;,]/).to be(true)
        end
      end

      it 'takes it off after the trigger\'s own words too, and starts no other script' do
        expect(heard(';x', 'put %2', trigger: '.run a $1')).to eq('x')
        expect(heard('.other', 'put %0')).to eq('.other')
        expect(heard('.other', "setvariable v %0\nput %v")).to eq('other')
        expect(heard('other', 'put .%1')).to eq('.other')
        expect(heard('other', "save %0\nput .%s")).to eq('.other')
        expect(heard('";x y"', "save %0\nput say %s")).to eq('say x y') # so a later script does not start one either
        expect(heard('";x y"', "setvariable v %0\nput say %v")).to eq('say x y"')
      end

      it 'leaves the script its own words, scripts and Lich commands' do
        expect(heard(';x y', 'put say %0')).to eq('say ;x y')
        expect(heard('bank', 'put ;go2 %1')).to eq(';go2 bank')
        expect(heard('bank', 'put .next %1')).to eq('bank')
        expect(heard('a_b, c', "setvariable v x %0\nput %v")).to eq('x a_b, c')
        expect(heard('x', 'put %0', trigger: '.run ;go2 bank')).to eq(';go2 bank') # nothing caught in it
      end
    end

    it 'leaves no part of a Lich command in a variable, even when it may send them' do
      suite.settings['script-lich'] = true
      [';', ', ', '%%b%% ;', '<c>;', ';go2 bank'].each do |value|
        start('.no', no: "setvariable x #{value}\nput after")
        expect(ended).to be(true), value
        expect(suite.script_vars).not_to have_key('x'), value
        expect(sent).to be_empty, value
      end
    end

    it 'stops one that keeps sending, or pauses for no time, without ever waiting' do
      { flood: "top:\nput look\ngoto top", spin: "top:\npause 0\ngoto top" }.each do |name, body|
        start(".#{name}", name => body)
        expect(ended).to be(true), name.to_s
        expect(sent.size).to be <= suite::SCRIPT_PUTS
        expect(Array.new(told.size) { told.pop }.join).to include('without ever waiting')
      end
      sent.clear
      # Real waits start the count again: sleeps here, and roundtime.
      stub_const("#{suite}::SCRIPT_PUTS", 2)
      start('.ok', ok: "put a\nput b\npause 0.01\nput c\nput d")
      expect([out, out, out, out]).to eq(%w[a b c d])
      left = [0.01, 0].cycle
      allow(suite).to receive(:script_roundtime) { left.next }
      start('.rt', rt: (1..6).map { |i| "put #{i}" }.join("\n"))
      expect(Array.new(6) { out }).to eq(%w[1 2 3 4 5 6])
    end

    it 'never lets what the game said start a command' do
      start('.hear', hear: "waitforre /says, \"(.*)\"/ said\nput %said")
      game("Mallory says, \"; .;killall\"\n<prompt time='1'>&gt;</prompt>\n")
      expect(out).to eq('killall')
      scripts(greet: 'put bow')
      suite.instance_variable_set(:@trigger_budget, 9)
      suite.trigger_send('$1', /says, "(.*)"/.match('Mallory says, ".greet"'))
      expect(out).to eq('.greet')
      suite.trigger_send('.greet', nil)
      expect(out).to eq('bow')
    end

    it 'stops one that goes round without waiting, on Esc, and when another starts' do
      start('.round', round: "a:\ngoto a")
      expect(ended).to be(true)
      told.pop
      expect(told.pop(timeout: 3)).to include('goes round without ever waiting')

      start('.long', long: "put one\npause 60\nput two", other: "put three\npause 60")
      expect(out).to eq('one')
      suite.script_command('.other')
      expect(out).to eq('three')
      expect(hooks.size).to eq(1)
      suite.macro_func('clear')
      expect(ended).to be(true)
      sleep 0.05
      expect(hooks).to be_empty
    end

    it 'stops on Esc with macros off too, and hands the page that key only while one runs' do
      suite.settings['macros-on'] = false
      esc = -> { suite.macro_keymap(recall: true).count { |k| k[:code] == 'Escape' && k[:state].zero? } }
      expect(esc.call).to eq(0)
      idle = suite.prompt_state
      start('.long', long: "put one\npause 60")
      expect(out).to eq('one')
      expect(esc.call).to eq(1)
      expect(suite.prompt_state).not_to eq(idle) # so the page is drawn again, with the key
      suite.macro_pressed('Escape', 0)
      expect(ended).to be(true)
      expect(esc.call).to eq(0)
      suite.settings['macros-on'] = true
      start('.long', long: "put one\npause 60")
      expect(esc.call).to eq(1)
    end

    it 'stops on an Esc that has a macro of its own, and does not run that' do
      suite.settings['macros'] = 'Esc => north'
      start('.long', long: "put one\npause 60")
      expect(out).to eq('one')
      suite.macro_pressed('Escape', 0)
      expect(ended).to be(true)
      expect(sent).to be_empty
      suite.macro_pressed('Escape', 0)
      expect(out).to eq('north')
    end

    it 'only gives up a macro\'s question on Esc, whatever macro Esc has, with a script or without' do
      suite.settings['macros'] = "F3! => ask \\?\nEsc => north"
      [true, false].each do |script|
        start('.long', long: "put one\npause 60") if script
        expect(out).to eq('one') if script
        suite.macro_pressed('F3', 0)
        expect(suite.macro_ask_hint).not_to be_nil
        key = suite.macro_keymap(recall: true).select { |k| k[:code] == 'Escape' && k[:state].zero? }
        expect(key).to eq([{ code: 'Escape', state: 0, in_text: true, pass: true }]) # while you type the answer too
        suite.macro_pressed('Escape', 0)
        expect(ended).to be(true)
        expect(suite.macro_ask_hint).to be_nil
        expect(sent).to be_empty
      end
      suite.macro_pressed('Escape', 0)
      expect(out).to eq('north')
    ensure
      suite.instance_variable_set(:@macro_ask, nil)
    end

    it 'counts on through scripts that start each other' do
      { 'itself' => { a: "put look\nput .a" },
        'each other' => { a: "put look\nput .b", b: "put look\nput .a" },
        'nothing but starts' => { a: 'put .b', b: 'put .a' } }.each do |name, bodies|
        sent.clear
        start('.a', **bodies)
        said = +''
        said << told.pop(timeout: 3).to_s until said.include?('without ever waiting') || said.size > 20_000
        expect(said).to include('without ever waiting'), name
        expect(ended).to be(true), name
        expect(sent.size).to be <= suite::SCRIPT_PUTS, name
      end
      # Steps alone, a few starts between them.
      stub_const("#{suite}::SCRIPT_STEPS", 50)
      steps = "counter add 1\n" * 20
      told.clear
      start('.a', a: "#{steps}put .b", b: "#{steps}put .a")
      expect(Array.new(4) { told.pop(timeout: 3).to_s }.last).to include('goes round without ever waiting')
    end

    it 'sends no more than the limit after one roundtime' do
      left = [0.01]
      allow(suite).to receive(:script_roundtime) { left.shift || 0 }
      start('.rt', rt: "put look\n" * 101)
      expect(ended).to be(true)
      expect(sent.size).to eq(suite::SCRIPT_PUTS)
    end

    it 'starts afresh from the player, and after a wait in the script before' do
      stub_const("#{suite}::SCRIPT_PUTS", 3)
      2.times do
        start('.a', a: "put 1\nput 2\nput 3")
        expect([out, out, out]).to eq(%w[1 2 3])
        expect(ended).to be(true)
      end
      start('.a', a: "put 1\nput 2\npause 0.01\nput .b", b: "put 3\nput 4")
      expect([out, out, out, out]).to eq(%w[1 2 3 4])
    end

    it 'starts no other script once Esc has stopped the one that asked for it' do
      scripts(a: 'pause 60', b: 'put never')
      suite.script_command('.a')
      asked = suite.instance_variable_get(:@script_run)
      suite.macro_pressed('Escape', 0)
      suite.script_start('.b', from: asked)
      expect(suite.script_running?).to be(false)
      expect(sent).to be_empty
    end

    # Holds the change from .a to .b where at says, until let go.
    def hold_switch(at)
      reached = Queue.new
      go = Queue.new
      hold = -> { (reached << true) && go.pop(timeout: 3) }
      if at == :before
        allow(suite::ScriptRun).to receive(:new).and_wrap_original do |make, *args|
          hold.call if args[0] == 'b'
          make.call(*args)
        end
      else
        log = told
        allow(suite).to receive(:msg) do |text|
          log << text
          hold.call if text.include?('b started')
        end
      end
      scripts(a: 'put .b', b: "put never\npause 60", c: "put fresh\npause 60")
      suite.script_command('.a')
      expect(reached.pop(timeout: 3)).to be(true)
      go
    end

    it 'starts the next script when nothing stops it' do
      hold_switch(:before) << true
      expect(out).to eq('never')
      expect(hooks.size).to eq(1)
    end

    it 'starts nothing when Esc comes while the next script is made ready' do
      go = hold_switch(:before)
      suite.macro_pressed('Escape', 0)
      go << true
      expect(sent.pop(timeout: 0.3)).to be_nil
      expect(suite.script_running?).to be(false)
      expect(hooks).to be_empty
    end

    it 'stops the next script when Esc comes as it takes over' do
      go = hold_switch(:during)
      esc = Thread.new { suite.macro_pressed('Escape', 0) }
      sleep 0.05
      go << true
      expect(esc.join(3)).not_to be_nil
      sent.clear
      expect(sent.pop(timeout: 0.3)).to be_nil
      expect(suite.script_running?).to be(false)
      expect(hooks).to be_empty
      expect(Array.new(told.size) { told.pop }.last).to include('b stopped')
    end

    it 'never puts a stopped script\'s next one in place of one the player started since' do
      go = hold_switch(:before)
      suite.macro_pressed('Escape', 0)
      suite.script_command('.c')
      expect(out).to eq('fresh')
      go << true
      expect(sent.pop(timeout: 0.3)).to be_nil
      expect(suite.instance_variable_get(:@script_run).name).to eq('c')
      expect(suite.script_running?).to be(true)
      expect(hooks.size).to eq(1)
    end

    it 'leaves no hook behind when stopped before it has begun' do
      allow(Thread).to receive(:new).and_wrap_original { |new, *_, &_| new.call { sleep } } # its own block never gets to run
      start('.long', long: 'pause 60')
      expect(hooks.size).to eq(1)
      suite.script_stop
      expect(hooks).to be_empty
    end

    it 'keeps only the newest of the game\'s lines for a step that comes later' do
      events = Queue.new
      1005.times { |i| suite::ScriptRun.watch(events, "<nav rm='12'/>Room #{i}\n") }
      expect(events.size).to be <= suite::SCRIPT_MAX_LINES
      last = nil
      last = events.pop until events.empty?
      expect(last).to eq([:line, 'Room 1004'])
    end

    it 'pauses and goes on' do
      start('.wait', wait: "put one\nwaitfor go\nput two")
      expect(out).to eq('one')
      suite.script_pause
      game("go\n<prompt time='1'>&gt;</prompt>\n")
      expect(sent.pop(timeout: 0.3)).to be_nil
      suite.script_pause
      expect(out).to eq('two')
    end

    it 'starts from a macro too, its variables filled in' do
      scripts(greet: 'put bow %1')
      suite.macro_run('look in my %sack', true)
      expect(out).to eq('look in my green sack')
      suite.macro_run('.greet %a', true)
      expect(out).to eq('bow apple')
      got = suite.macro_parse('F5 => {right drawer}')
      expect(got[:func]).to eq('right drawer')
      expect(suite).to receive(:drawer_toggle).with('right')
      suite.macro_func(got[:func])
    end

    ['\r', '\n', '\x', '\p', '\r\p'].each do |mark|
      it "adds no command to a macro through a variable with #{mark} in it" do
        start('.set', set: "setvariable a wave#{mark};e echo 1\nput done")
        expect(out).to eq('done')
        suite.macro_run('%a', true)
        expect(out).to eq("wave#{mark};e echo 1")
        suite.macro_run('look\r%a\rbow', true)
        expect(Array.new(3) { out }).to eq(['look', "wave#{mark};e echo 1", 'bow'])
        expect(sent).to be_empty
      end
    end

    it 'cuts a macro before its variables go in, and still knows \p, \x, \a, \? and @' do
      suite.settings['variables'] = { 'a' => 'red\rapple\?', 'b' => 'bow' }
      allow(suite).to receive_messages(sleep: nil, macro_target: 'troll')
      suite.macro_run('get %a%\p now\r%b% \a\rlost\x%b', true)
      expect(Array.new(3) { out }).to eq(['get red\rapple\? now', 'bow troll', 'bow'])
      suite.macro_run('%b% \?', true)
      expect(sent).to be_empty
      suite.macro_answer('low')
      expect(out).to eq('bow low')
      suite.macro_run('say @ to %b', false)
      expect(suite.prompt_text).to eq('say  to bow')
      expect(suite.instance_variable_get(:@prompt_caret)).to eq(4)
      expect(sent).to be_empty
    end

    it 'keeps no value that is part of a Lich command once another is put before it' do
      ['>;e echo 1', 'c>;e echo 1', '<c>;e echo 1', '%%b;e echo 1', '%%b%%%%d%%, thing', ' @;go2 bank'].each do |value|
        start('.no', no: "setvariable x #{value}\nput after")
        expect(sent.pop(timeout: 0.2)).to be_nil, value
        expect(suite.script_vars).not_to have_key('x'), value
      end
      ['c, then d', 'hello, you', '%%b is here; bow', '<clasp>'].each do |value|
        start('.yes', yes: "setvariable x #{value}\nput after")
        expect(out).to eq('after'), value
      end
    end

    it 'takes the start of a Lich command off what a pattern catches' do
      ['<c>;e echo 1', ';<c>;e echo 1', '%b;e echo 1'].each do |said|
        start('.hear', hear: "put one\nwaitforre /says (.*)/ x\nput two")
        expect(out).to eq('one')
        game("Foo says #{said}\n<prompt time='1'>&gt;</prompt>\n")
        expect(out).to eq('two')
        expect(suite.script_vars['x']).to eq('e echo 1'), said
      end
    end

    it 'passes the game\'s text on untouched, whatever a script does with it' do
      start('.wait', wait: "put one\nwaitfor never")
      out
      text = "<b>x</b>\n" * 1500
      expect(hooks.values.first.call(text)).to equal(text)
      expect(hooks.values.first.call(nil)).to be_nil
    end
  end

  describe 'the window in IMPORT/EXPORT' do
    let(:mover) { suite::WindowMover }
    let(:page) { Struct.new(:window_geometry).new({ width: 1200, height: 800, position: [10, 20] }) }
    let(:saved) { { 'width' => 1900, 'height' => 1000, 'position' => [-1920, 5] } }
    let(:told) { [] }

    around do |example|
      was = Marshal.load(Marshal.dump(suite.settings))
      example.run
    ensure
      suite.settings.replace(was)
      %i[@suite_page @window_goal @window_kept @scale_changed].each { |v| suite.instance_variable_set(v, nil) }
    end

    before do
      suite.instance_variable_set(:@suite_page, page)
      allow(suite).to receive(:save_settings)
      allow(suite).to receive(:msg) { |t| told << t }
      allow(mover).to receive(:ready?).and_return(true)
      stub_const('Lode::Char', double(name: 'Tester'))
    end

    def tick(times) = (1..times).each { |i| suite.window_goal_tick(Time.now + i * 10) }

    it 'opens IMPORT/EXPORT on your newest LODE file, else the newest of Saga\'s, and exports to the file you exported to last' do
      Dir.mktmpdir('lodetx') do |dir|
        allow(suite).to receive_messages(lich_folder: dir, wrayth_own_files: [])
        allow(Dir).to receive(:home).and_return(File.join(dir, 'nobody'))
        was = suite.settings['export-name']
        suite.settings.delete('export-name')
        saga = ->(name, age) { File.write(File.join(dir, name), '{"characterSettings": {}}'); File.utime(Time.now - age, Time.now - age, File.join(dir, name)) }
        saga.('saga-settings.json', 900)
        saga.('newer-saga.json', 300)
        # someone new: the newest of Saga's, and a name of their own to export to
        dr = suite.transfer_draft
        expect(File.basename(dr['file'])).to eq('newer-saga.json')
        expect(dr['name']).to eq('lode-Tester.json')
        expect(suite.transfer_view(dr)).to include(outs: [], out_file: nil)
        # once a LODE file is here it is the one, whatever its age; LODE's lead the list
        suite.transfer_export(File.join(dir, 'mine.json'), ['window'])
        suite.transfer_export(File.join(dir, 'other.json'), ['window'])
        File.utime(Time.now - 5000, Time.now - 5000, File.join(dir, 'mine.json'))
        File.utime(Time.now - 4000, Time.now - 4000, File.join(dir, 'other.json'))
        suite.settings['export-name'] = 'mine.json'
        dr = suite.transfer_draft
        expect(dr['files'].first(2).map { |_, kind, _| kind }).to eq(%w[lode lode])
        expect(File.basename(dr['file'])).to eq('other.json')
        expect(dr['name']).to eq('mine.json')
        view = suite.transfer_view(dr)
        expect(view[:outs].map { |_, label| label[/\A\S+/] }).to eq(%w[other.json mine.json])
        expect(view[:out_file]).to eq(1)
        # picking one of them to export over is the yes to replacing it
        suite.instance_variable_set(:@dialog, { draft: dr, ed: 0 })
        suite.transfer_event(:out_file, '0')
        expect(dr.values_at('name', 'replace')).to eq(['other.json', File.join(dir, 'other.json')])
        expect(suite.transfer_collect(['prefs'])['prefs']).not_to have_key('export-name')
      ensure
        suite.instance_variable_set(:@dialog, nil)
        was ? suite.settings['export-name'] = was : suite.settings.delete('export-name')
      end
    end

    it 'locks the window to a size: it opens at it, goes back to it, and a lock with no size takes the size it has' do
      page = Struct.new(:window_geometry).new({ width: 1000, height: 700, position: [10, 20] })
      suite.instance_variable_set(:@suite_page, page)
      suite.instance_variable_set(:@window_goal, nil)
      suite.instance_variable_set(:@window_lock_at, nil)
      suite.instance_variable_set(:@window_kept, nil)
      suite.instance_variable_set(:@scale_changed, false)
      moves = []
      allow(Lode::WindowMover).to receive(:ready?).and_return(true)
      allow(Lode::WindowMover).to receive(:nudge) { |_title, *by| moves << by; :moved }
      suite.settings.merge!('window-lock' => false, 'window-width' => 0, 'window-height' => 0)
      expect(suite.window_lock).to be_nil
      suite.window_lock_tick
      expect(suite.settings['window-width']).to eq(0) # not locked: nothing is taken
      # locked with no size: the size it has now
      suite.settings['window-lock'] = true
      expect(suite.window_lock_value('window-width')).to eq(1000)
      suite.window_lock_tick
      expect(suite.window_lock).to eq([1000, 700])
      expect(suite.instance_variable_get(:@window_goal)).to be_nil
      # the window comes back another size: it is taken back, by how far off it is, its place left alone
      page.window_geometry = { width: 1016, height: 739, position: [10, 20] }
      now = Time.now
      suite.window_lock_tick(now)
      suite.window_goal_tick(now + 10)
      expect(moves).to eq([[0, 0, -16, -39]])
      # while that goes on, and for a while after a window that will not take it, it is left alone
      suite.instance_variable_set(:@window_goal, nil)
      suite.window_lock_tick(now + 1)
      expect(suite.instance_variable_get(:@window_goal)).to be_nil
      suite.window_lock_tick(now + 60)
      expect(suite.instance_variable_get(:@window_goal)).to include(lock: true)
      suite.instance_variable_set(:@window_goal, nil)
      # what is remembered for the next start is the locked size, and the place it was left at
      suite.remember_window(width: 1016, height: 739, position: [30, 40])
      expect(suite.settings['window']).to eq('width' => 1000, 'height' => 700, 'position' => [30, 40])
      # a window that cannot be moved is not set aside for the next start, as a file's is
      allow(Lode::WindowMover).to receive(:nudge).and_return(nil)
      suite.window_lock_tick(now + 120)
      suite.window_goal_tick(now + 130)
      expect(suite.instance_variable_get(:@window_kept)).to be_nil
      expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('window-lock', 'window-width', 'window-height', 'window-lock-own')
      # the title bar goes to the top once for each window opened, and only with its switch on
      tops = []
      allow(Lode::WindowMover).to receive(:top) { |title| tops << title; :moved }
      suite.instance_variable_set(:@window_topped, nil)
      suite.window_top_tick
      suite.settings['window-top'] = true
      2.times { suite.window_top_tick }
      expect(tops.size).to eq(1)
      suite.settings['window-top'] = false
      # at its own size in a window of just that size the page gives up its last pixel, so no scroll bar comes for a fraction
      m = LodeSpec.fresh_model(l6: suite.l6_view).merge(scale: 1.0, window: nil)
      _, w, h, = suite.fit(m)
      expect(suite.fit(m.merge(inner: [w, h + 1]))[1, 2]).to eq([w - 1, h - 1])
      expect(suite.fit(m.merge(inner: [w - 1, h]))[1, 2]).to eq([w - 2, h - 2]) # a pixel short of it too
      expect(suite.fit(m.merge(inner: [w + 40, h + 40]))[1, 2]).to eq([w, h]) # room to spare: whole
      expect(suite.fit(m.merge(inner: [w - 200, h - 200]))[1, 2]).to eq([w, h]) # far too small: whole, and it scrolls
      expect(suite.page_size(m.merge(inner: [w, h + 1]))).to eq([w, h + 1]) # its own size is still the whole of it
      # Okay with that box ticked: the lock is the arrangement's own size, and the box is never kept
      allow(suite).to receive(:window_own_size).and_return([1480, 905])
      fields = suite.dialog_settings_fields
      expect(suite.settings_save({ 'window-lock-own' => false }, fields)).to eq([])
      expect(suite.window_lock).to eq([1000, 700])
      expect(suite.settings_save({ 'window-lock-own' => true }, fields)).to eq(%w[window-width window-height])
      expect(suite.window_lock).to eq([1480, 905])
      expect(suite.settings).not_to have_key('window-lock-own')
      allow(suite).to receive(:window_own_size).and_return([0, 0])
      expect(suite.settings_save({ 'window-lock-own' => true }, fields)).to eq([])
    ensure
      suite.settings.merge!('window-lock' => false, 'window-width' => 0, 'window-height' => 0)
      suite.settings.delete('window')
      %i[@suite_page @window_goal @window_lock_at].each { |v| suite.instance_variable_set(v, nil) }
    end

    it 'writes the size and place the window has now, and reads them back' do
      Dir.mktmpdir do |dir|
        suite.settings['window'] = { 'position' => [1, 1] } # as after a new Size
        file = File.join(dir, 'x.json')
        suite.transfer_export(file, ['window'])
        got = suite.transfer_read(file)
        expect(got[:cats]).to eq('window' => { 'window' => { 'width' => 1200, 'height' => 800, 'position' => [10, 20] } })
        expect(got[:counts]['window']).to eq([1, '1200 x 800 at 10, 20'])
      end
    end

    it 'is a choice of its own, never part of the preferences' do
      expect(suite.transfer_keys('prefs')).not_to include('window')
      expect(suite.transfer_clean('prefs', { 'window' => saved })).to be_empty
      expect(suite.transfer_count('window', nil)).to eq([0, 'none'])
    end

    it 'takes only a window that could be one' do
      expect(suite.window_clean(saved)).to eq(saved)
      expect(suite.window_clean(saved.merge('position' => [1, 'x'], 'more' => 1))).to eq('width' => 1900, 'height' => 1000)
      [nil, [], {}, saved.merge('width' => 5), saved.merge('height' => 1e9), { 'position' => [1, 2] }].each do |bad|
        expect(suite.window_clean(bad)).to eq(:bad), bad.inspect
      end
    end

    it 'goes there from OK in the dialog, and stops once the page says it is there' do
      moves = []
      allow(mover).to receive(:nudge) do |_title, x, y, w, h|
        moves << [x, y, w, h]
        g = page.window_geometry
        # The first move lands short, as between screens of different scales.
        k = moves.size == 1 ? 0.5 : 1
        page.window_geometry = { width: g[:width] + (w * k).to_i, height: g[:height] + (h * k).to_i,
                                 position: [g[:position][0] + (x * k).to_i, g[:position][1] + (y * k).to_i] }
        :moved
      end
      allow(suite).to receive_messages(transfer_backup: 'b.json', dialog_close: nil, story_repaint: nil)
      file = { path: 'x.json', kind: 'lode', cats: { 'window' => { 'window' => saved } }, counts: { 'window' => [1, ''] } }
      suite.instance_variable_set(:@dialog, { kind: 'transfer', tab: 0, draft: { 'loaded' => file, 'picks' => ['window'], 'merge' => true } })
      suite.transfer_ok({})
      expect(told.last).to include('goes to the file\'s size and place')
      tick(5)
      expect(moves.size).to eq(2)
      expect(suite.window_now).to eq(saved)
      expect(suite.instance_variable_get(:@window_goal)).to be_nil
    ensure
      suite.instance_variable_set(:@dialog, nil)
    end

    it 'gives up on a window that will not go' do
      calls = 0
      allow(mover).to receive(:nudge) { calls += 1; :moved }
      suite.window_go(saved)
      tick(20)
      expect(calls).to eq(suite::WINDOW_TRIES)
      expect(suite.instance_variable_get(:@window_goal)).to be_nil
    end

    it 'uses only the size where no screen shows that place' do
      seen = []
      allow(mover).to receive(:nudge) { |_t, *m| seen << m; seen.size == 1 ? :away : :moved }
      suite.window_go(saved)
      tick(2)
      expect(seen).to eq([[-1930, -15, 700, 200], [0, 0, 700, 200]])
      expect(told.last).to include('a screen this computer does not have')
    end

    it 'keeps it for the next start where the window cannot be moved' do
      allow(mover).to receive(:ready?).and_return(false)
      expect(suite.window_go(saved)).to eq(:later)
      suite.remember_window(width: 700, height: 700, position: [0, 0])
      expect(suite.settings['window']).to eq(saved)

      suite.instance_variable_set(:@window_kept, nil)
      allow(mover).to receive_messages(ready?: true, nudge: nil)
      expect(suite.window_go(saved)).to eq(:now)
      tick(1)
      suite.remember_window(width: 700, height: 700, position: [0, 0])
      expect(suite.settings['window']).to eq(saved)
      expect(told.last).to include('when LODE starts again')
    end

    it 'keeps the imported size over a new Size not used yet' do
      suite.instance_variable_set(:@scale_changed, true)
      suite.window_go(saved)
      suite.remember_window(width: 1900, height: 1000, position: [-1920, 5])
      expect(suite.settings['window']).to eq(saved)
    end
  end
  describe 'what you carry, followed from the game' do
    item = Struct.new(:id, :relation, :parent_item, :name, :contents, :shut) do
      def noun = name.split.last
      def long = nil
      def container? = %w[sack harness box].include?(noun)
      def closed? = shut == :closed
      def locked? = shut == :locked
      def total_weight = 1
    end
    snapshot = Struct.new(:all, :room_id, :at_feet) { def [](id) = all.find { |it| it.id == id } }

    let(:live) { suite::InvLive.new }
    let(:snap) do
      sack = item.new('1', 'worn', nil, 'a leather sack', [])
      harness = item.new('2', 'worn', nil, 'a plain harness', [])
      sword = item.new('3', 'righthand', nil, 'a steel sword', [])
      gem = item.new('4', 'in', sack, 'a blue gem', [])
      sack.contents << gem
      rock = item.new('9', 'room', nil, 'a grey rock', [])
      snapshot.new([sack, harness, sword, gem, rock], '100', [])
    end
    def where = live.view.all.to_h { |it| [it.name, it.parent_id || it.relation] }

    link = ->(id, name) { "<a exist=\"#{id}\" noun=\"#{name.split.last}\">#{name}</a>" }
    box = lambda do |key, id, name, *things|
      "<clearContainer id=\"#{key}\"/><inv id='#{key}'>In the #{link.(id, name)}:</inv>" + things.map { |i, n| "<inv id='#{key}'> a #{link.(i, n)}</inv>" }.join
    end

    it 'starts from a snapshot, without what is on the ground' do
      expect(live.view).to be_nil
      live.start(snap)
      expect(where).to eq('a leather sack' => 'worn', 'a plain harness' => 'worn', 'a steel sword' => 'righthand', 'a blue gem' => '1')
      expect(live.view).to equal(live.view)
    end

    it 'follows a container the game lists again, by its id or as the stow container' do
      live.start(snap)
      live.feed(box.('1', '1', 'sack', ['5', 'red gem']))
      expect(live.view['1'].contents.map(&:name)).to eq(['a red gem'])
      live.feed(box.('stow', '1', 'sack', ['5', 'red gem'], ['6', 'coin']))
      expect(live.view['1'].contents.map(&:id)).to eq(%w[5 6])
      live.feed(box.('1', '1', 'sack'))
      expect(live.view['1'].contents).to be_empty
    end

    it 'follows the hands and the worn list' do
      live.start(snap)
      live.feed('<right>Empty</right><left exist="4" noun="gem">blue gem</left>')
      expect(where).to include('a blue gem' => 'lefthand')
      expect(where).not_to have_key('a steel sword')
      live.feed("<pushStream id='inv'/>Your worn items are:\n")
      live.feed("  a #{link.('1', 'leather sack')}\n")
      live.feed("  a #{link.('3', 'steel sword')} with a red hilt\n")
      live.feed('<popStream/>')
      expect(where).to eq('a leather sack' => 'worn', 'a steel sword' => 'worn', 'a blue gem' => 'lefthand')
    end

    it 'reads where a thing went from the line when the game does not list the container' do
      live.start(snap)
      live.feed('<right>Empty</right>')
      live.feed("You hang the #{link.('3', 'steel sword')} from one of the straps on your #{link.('2', 'plain harness')}.")
      expect(where['a steel sword']).to eq('2')
      live.feed('<right exist="3" noun="sword">steel sword</right>')
      live.feed("You draw the #{link.('3', 'steel sword')} from your #{link.('2', 'plain harness')}.")
      expect(where['a steel sword']).to eq('righthand')
    end

    it 'keeps no item that was sold, or made part of a bundle' do
      live.start(snap)
      live.feed('<right>Empty</right>')
      live.feed("You add your #{link.('3', 'steel sword')} to your bundle of #{link.('8', 'swords')} inside your #{link.('1', 'leather sack')}.")
      expect(where).not_to have_key('a steel sword')
    end

    it 'lists a new bundle in place of what it was made of' do
      live.start(snap)
      live.feed('<right>Empty</right>')
      live.feed("As you place your #{link.('3', 'steel sword')} inside your #{link.('1', 'leather sack')}, you notice another #{link.('4', 'blue gem')} " \
                "inside the #{link.('1', 'sack')} and carefully arrange the two #{link.('8', 'steel swords')} into a neat bundle.")
      expect(live.view['1'].contents.map(&:name)).to eq(['a blue gem', 'steel swords'])
    end

    # What *lode gone would add between two looks at what you carry.
    def lost(before) = suite.gone_entries(before, now = suite.gone_mine(live.view), {}, before.keys - now.keys).map { |g| g['item'] }

    before do
      stub_const('XMLData', double(room_id: 1, room_title: '[Here]'))
      allow(suite).to receive(:disarm_room).and_return(1)
    end

    it 'keeps what is in the stow container when it is closed' do
      live.start(snap)
      live.feed(box.('stow', '1', 'sack', ['4', 'blue gem'], ['5', 'red gem']))
      had = suite.gone_mine(live.view)
      live.feed("<clearContainer id=\"stow\"/>\r\n")
      live.feed("The #{link.('1', 'leather sack')} is closed.\r\n")
      expect(live.view['1'].contents.map(&:id)).to eq(%w[4 5])
      live.feed('<clearContainer id="1"/>')
      expect(lost(had)).to be_empty
      live.feed("<clearContainer id=\"stow\"/><inv id='stow'>In the #{link.('1', 'sack')}:</inv><inv id='stow'> nothing</inv>")
      expect(live.view['1'].contents).to be_empty # open, and nothing in it
    end

    it 'follows LOOT into each container it names' do
      snap.all << item.new('10', 'worn', nil, 'a gem sack', [])
      live.start(snap)
      had = suite.gone_mine(live.view)
      ["<pushStream id='loot'/>", 'You search the area and find:', "  (stowed in a #{link.('10', 'gem sack')})", "   a #{link.('21', 'red gem')}", "   some #{link.('22', 'gold dust')}",
       "  (stowed in a #{link.('1', 'leather sack')})", "   a #{link.('23', 'steel wand')}", "  (stowed in a #{link.('99', 'strange sack')})", "   a #{link.('24', 'lost wand')}",
       'Looted 4 items.', "<popStream id='loot'/>", "   a #{link.('25', 'grey rock')} is here."].each { |line| live.feed("#{line}\r\n") }
      expect(where).to include('a red gem' => '10', 'some gold dust' => '10', 'a steel wand' => '1', 'a blue gem' => '1')
      expect(where.keys).not_to include('a lost wand', 'a grey rock')
      expect(lost(had)).to be_empty
      # From a hand too, as when the last thing looted went to one first.
      live.feed("<left exist=\"26\" noun=\"box\">iron box</left>\r\n")
      held = suite.gone_mine(live.view)
      live.feed("<left>Empty</left>\r\n")
      live.feed("  (stowed in a #{link.('1', 'leather sack')})\r\n")
      live.feed("   an #{link.('26', 'iron box')}\r\n")
      expect(where['iron box']).to eq('1')
      expect(lost(held)).to be_empty
    end

    it 'has the game asked once more after a shop buys out of a container of yours' do
      live.start(snap)
      had = suite.gone_mine(live.view)
      jeweler = "The <pushBold/>#{link.('-28', 'jeweler Zed')}<popBold/> takes the %s, inspects the contents carefully, and removes the gems she is interested in.  She hands it back to %s.\r\n"
      live.feed(format(jeweler, link.('88', 'black longcoat'), link.('-31', 'Pel')))
      expect(live.unsure).to be_nil
      live.feed(format(jeweler, link.('1', 'leather sack'), 'you'))
      expect(live.unsure).not_to be_nil
      expect(live.still).to be < 5
      expect(lost(had)).to be_empty
    end

    it 'goes by the lines sent while a snapshot was read, not the older snapshot' do
      live.asking
      live.feed(box.('1', '1', 'sack'))
      live.start(snap)
      expect(live.view['1'].contents).to be_empty
    end

    it 'says so when something it knows nothing about is put on' do
      live.start(snap)
      worn = ->(*ids) { "<pushStream id='inv'/>#{ids.map { |i| "a #{link.(i, 'thing')}\n" }.join}<popStream/>" }
      live.feed(worn.('1', '2'))
      expect(live.unsure).to be_nil
      live.feed(worn.('1', '2', '7'))
      expect(live.unsure).not_to be_nil
    end

    describe 'asking the game' do
      let(:feed) do
        Class.new do
          attr_reader :asked, :current

          def initialize(snap) = (@snap = snap) && (@asked = 0)
          def feed_available? = true

          def refresh
            @asked += 1
            @current = @snap.dup
          end
        end.new(snap)
      end

      before do
        %i[@inv_live @inv_thread @inv_next @inv_probe @inv_ask @inv_told].each { |v| suite.instance_variable_set(v, nil) }
        @now = 1000.0
        allow(suite).to receive(:l6_now) { @now }
        allow(suite).to receive(:inv_feed).and_return(feed)
      end

      after { %i[@inv_live @inv_thread @inv_next @inv_probe @inv_ask @inv_told].each { |v| suite.instance_variable_set(v, nil) } }

      def tick(still: 60, force: false)
        @now += 60
        allow(suite.inv_live).to receive(:still).and_return(still)
        suite.inv_refresh(suite.inv_feed, force: force)
        suite.instance_variable_get(:@inv_thread)&.join
      end

      it 'asks once, and not again while boxes are opened and hands change' do
        tick
        expect(feed.asked).to eq(1)
        5.times do |i|
          suite.inv_line(box.('1', '1', 'sack', [(20 + i).to_s, 'red gem']))
          suite.inv_line("<left exist=\"#{40 + i}\" noun=\"box\">iron box</left>")
          tick
        end
        expect(feed.asked).to eq(1)
        expect(suite.inv_view(feed)['1'].contents.map(&:id)).to eq(['24'])
      end

      it 'asks for REFRESH, and after INVENTORY QUANTITY once nothing is moving' do
        tick
        tick(force: true)
        expect(feed.asked).to eq(2)
        suite.inv_line("You are carrying 12 items.\n")
        tick(still: 0)
        expect(feed.asked).to eq(2)
        2.times { tick }
        expect(feed.asked).to eq(3)
      end

      it 'never has two requests out at once: a look is dropped, a move waits its turn' do
        out = 0
        most = 0
        gate = Queue.new
        allow(feed).to receive(:refresh) do
          most = [most, out += 1].max
          gate.pop(timeout: 3)
          out -= 1
          snap.dup
        end
        reads = [Thread.new { suite.inv_read(feed) }]
        sleep 0.01 until out == 1
        suite.instance_variable_set(:@inv_thread, nil)
        suite.inv_refresh(feed, force: true)
        expect(suite.instance_variable_get(:@inv_thread)).to be_nil
        allow(suite).to receive(:checkrt).and_return(0)
        allow(suite.inv_live).to receive(:still).and_return(60)
        %i[@feet_thread @feet_next].each { |v| suite.instance_variable_set(v, nil) }
        suite.instance_variable_set(:@feet_dirty, true)
        suite.refresh_feet(feed)
        expect(suite.instance_variable_get(:@feet_thread)).to be_nil
        expect(suite.instance_variable_get(:@feet_dirty)).to be(true) # asked for once this one is in
        reads << Thread.new { suite.inv_read(feed) }
        sleep 0.05
        expect(out).to eq(1)
        2.times { gate << 1 }
        expect(reads.map { |t| t.join(5)&.value }).to all(be_truthy)
        expect(most).to eq(1)
      ensure
        2.times { gate << 1 }
        reads.each { |t| t.join(4) }
        %i[@feet_thread @feet_next @feet_dirty].each { |v| suite.instance_variable_set(v, nil) }
      end

      it 'asks once after a sale, and again for what was put on while it was read' do
        tick
        suite.inv_line("Zed takes the #{link.('1', 'leather sack')}, inspects the contents carefully and removes the items he is interested in.  Zed hands it back to you, along with 5 silver.\r\n")
        3.times { tick }
        expect(feed.asked).to eq(2)
        worn = "<pushStream id='inv'/>a #{link.('1', 'leather sack')}\na #{link.('2', 'plain harness')}\na #{link.('7', 'new cloak')}\n<popStream/>"
        allow(feed).to receive(:refresh).and_wrap_original do |ask|
          suite.inv_line(worn) if feed.asked == 2
          ask.call
        end
        tick(force: true)
        expect(suite.inv_live.unsure).not_to be_nil # the look was older than the cloak
        2.times { tick }
        expect(feed.asked).to be >= 4
      end

      it 'takes the last one Lich had for no answer' do
        tick
        same = feed.current
        allow(feed).to receive(:refresh).and_return(same)
        expect(suite.inv_read(feed)).to be_nil
      end
    end
  end

  describe "every container opened or shut at once" do
    box = Struct.new(:id, :contents, :lock) do
      def container? = true
      def locked? = lock == true
    end
    thing = Struct.new(:id) { def container? = false }
    snap_of = Struct.new(:worn) { def [](_id) = nil }

    before { suite.inv_open.clear }
    after { suite.inv_open.clear }

    it "opens the ones inside others too, leaves locked ones, and shuts them all again" do
      inner = box.new("3", [thing.new("4")])
      chest = box.new("5", [], true)
      sack = box.new("1", [thing.new("2"), inner, chest])
      allow(suite).to receive_messages(inv_feed: :feed, inv_view: snap_of.new([sack, box.new("6", [])]), inv_hands: {})
      expect(suite.inv_click({ kind: :open_all })).not_to be(false)
      expect(suite.inv_open).to eq("1" => true, "3" => true, "6" => true)
      suite.inv_click({ kind: :shut_all })
      expect(suite.inv_open).to be_empty
    end

    it "lists your hands first, or leaves them out by its switch" do
      allow(suite).to receive_messages(part_read?: true, inv_feed: :feed, inv_refresh: nil, inv_view: snap_of.new([]), inv_settle: nil, inv_count: 0, inv_note: nil, save_settings: nil,
                                       inv_hands: { 'right' => { id: '9', name: 'a steel sword', noun: 'sword' } })
      suite.settings.delete('inventory-hands')
      expect(suite.inventory_state({})[:rows].map { |r| [r[:kind], r[:side], r[:name]] }).to eq([[:hand, 'right', 'a steel sword'], [:hand, 'left', nil]])
      suite.inventory_hands_set(false)
      expect(suite.inventory_state({})[:rows]).to eq([])
      suite.inventory_hands_set(true)
      expect(suite.inventory_state({})[:rows].size).to eq(2)
      expect(suite::PART_SWITCHES['inventory']).to eq('inventory-hands' => 'true')
      expect(suite.inv_places).to eq('a container or an empty hand')
      suite.inventory_hands_set(false) # (no hand to let go over)
      expect(suite.inv_places).to eq('a container')
    ensure
      suite.settings.delete('inventory-hands')
    end

    it "does nothing before the inventory is read" do
      allow(suite).to receive_messages(inv_feed: nil, inv_view: nil)
      suite.inv_click({ kind: :open_all })
      expect(suite.inv_open).to be_empty
    end
  end

  describe 'playing without a mouse' do
    let(:settings) { suite.settings }
    let(:ivars) { %i[@kb @kb_last @kb_drawn @kb_said @l6_arrange @l6_size @l6_menu @design_menu] }
    let(:events) { Queue.new }

    before do
      ivars.each { |v| suite.instance_variable_set(v, nil) }
      allow(suite).to receive(:save_settings)
      settings['access-key'] = 'Alt+K'
    end

    after do
      ivars.each { |v| suite.instance_variable_set(v, nil) }
      %w[access-key simple-page simple-open].each { |k| settings.delete(k) }
      suite.dialog_close
    end

    def page(**extra)
      tb = @tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
      model = { window: [1500, 900], l6: { rects: suite.l6_layout[0] }, kb: suite.kb_state, kb_said: suite.kb_said, dialog: suite.dialog_view }
      suite.render(tb, model.merge(spec.busy_model(**extra)), spec.art, events)
      @tree = tb.build
    end

    def of_type(type) = @tree.each.select { |c| c.type.to_s == type }
    def kb_name = of_type('button').find { |c| c.cid.include?('button:kb_') }.props[:a11y_label]
    def facility(name) = @tb.facilities[name]
    def regions = of_type('composite').flat_map { |c| Array(c.props[:layers]) }.select { |l| l[:kind].to_s == 'region' }
    def key(code, state = 0) = suite.kb_key(code, state).tap { page }

    describe 'the keyboard cursor' do
      it 'turns on by its key and goes from stop to stop, one real button at a time' do
        page
        expect(suite.kb_key('Tab', 0)).to be(false)
        key('KeyK', 8)
        first = suite.kb_now
        names = Array.new(12) { key('Tab') && kb_name }
        expect(names.uniq.size).to be > 8
        expect(of_type('button').count { |b| b.cid.include?('button:kb_') }).to eq(1)
        12.times { key('Tab', 1) }
        expect(suite.kb_now).to include(first.slice(:part, :key))
        key('Escape')
        expect(suite.kb_state).to be_nil
      end

      it 'has a stop for everything the page lets a mouse press' do
        page
        key('KeyK', 8)
        stops = suite.instance_variable_get(:@kb_drawn)[:stops].map { |s| s[:key].to_s.sub(/#\d+\z/, '') }
        missing = regions.select { |r| r[:activates] }.map { |r| r[:key].to_s } - stops
        expect(missing).to be_empty
      end

      it 'keeps its place while the page redraws, and leaves the key to a macro that has it' do
        page
        key('KeyK', 8)
        5.times { key('ArrowDown') }
        at = suite.kb_now
        3.times { page(health: [100, 300]) }
        expect(suite.kb_now).to include(at.slice(:part, :key))
        suite.kb_stop
        allow(suite).to receive(:macro_has?).and_return(true)
        expect(suite.kb_key('KeyK', 8)).to be(false)
      end

      it 'presses what the button was drawn over, never what took its place' do
        page
        key('KeyK', 8)
        200.times { suite.kb_now[:key].start_with?('exit_') ? break : key('Tab') }
        press = of_type('button').find { |b| b.cid.include?('button:kb_') }
        act = @tb.bindings.find { |(cid, event), _| cid == press.cid && event.to_s == 'activate' }.last
        pressed = []
        allow(suite).to receive(:handle_region) { |k| pressed << k }
        drawn = suite.instance_variable_get(:@kb_drawn)
        act.call(Struct.new(:payload).new({}))
        other = drawn[:stops].map { |st| st.merge(key: "other_#{st[:key]}") }
        suite.instance_variable_set(:@kb_drawn, drawn.merge(stops: other))
        ev = events.pop
        suite.kb_handle(ev)
        expect(pressed).to be_empty
        suite.instance_variable_set(:@kb_drawn, drawn)
        suite.kb_handle(ev)
        expect(pressed.size).to eq(1)
      end

      it 'takes any of the keys SETTINGS offers' do
        suite::KB_KEY_CHOICES.each do |name|
          settings['access-key'] = name
          expect(suite.kb_key_set.nil?).to eq(name.empty?), name
        end
      end

      it 'keeps Tab, the arrows and Esc when its key is set to none while it is on' do
        page
        key('KeyK', 8)
        settings['access-key'] = ''
        expect(suite.kb_key_set).to be_nil
        expect(suite.kb_keymap([])).to include({ code: 'Escape', state: 0, in_text: true }, { code: 'Tab', state: 0, in_text: true }, { code: 'ArrowDown', state: 0, in_text: false })
        key('Escape')
        expect(suite.kb_state).to be_nil
        macros = [{ code: 'F1', state: 0 }]
        expect(suite.kb_keymap(macros)).to eq(macros) # off, and no key to turn it on: the macros alone
      end

      it 'says the time left on a row as the cursor comes, and not every second after' do
        layers = [{ kind: :region, key: 'tmc_1', label: 'Haste: cast it', activates: true, x1: 0, y1: 0, x2: 90, y2: 10 }, { kind: :label, text: '12:34', x: 60, y: 0, w: 30, h: 10 }]
        stop = suite.kb_regions('timers', layers, { x: 0, y: 0 }, 1.0).first
        expect(suite.kb_spoken({ n: 1 }, stop)).to eq('Haste: cast it, 12:34 left')
        later = stop.merge(clock: { text: '12:33' })
        expect(suite.kb_spoken({ n: 1 }, later)).to eq('Haste: cast it, 12:34 left')
        expect(suite.kb_spoken({ n: 2 }, later)).to eq('Haste: cast it, 12:33 left')
        now = Time.now.to_f * 1000
        words = [30, 90, 3_590, 7_300].map { |secs| suite.kb_word({ text: '0s', countdown: { end: now + (secs * 1000), format: 'compact' } }) }
        expect(words).to eq(%w[30s 2m 1h 3h])
      ensure
        suite.instance_variable_set(:@kb_time, nil)
      end

      it 'moves and sizes a part while the layout is arranged' do
        suite.instance_variable_set(:@l6_arrange, true)
        suite.instance_variable_set(:@kb_drawn, { stops: [{ part: 'hands', key: 'part', kind: :part, x: 0, y: 0, w: 9, h: 9 }], i: 0 })
        suite.kb_start
        x, y, w, h = suite.l6_layout[0]['hands']
        saved = []
        allow(suite).to receive(:l6_save) { |id, rect| saved << [id, rect] }
        suite.kb_key('ArrowRight', 0)
        suite.kb_key('ArrowDown', 1)
        expect(saved).to eq([['hands', [x + 10, y, w, h]], ['hands', [x, y, w, h + 10]]])
        expect(suite.kb_said[:text]).to match(/across, \d+ down/)
      end
    end

    describe 'Alt and a letter, while the cursor is on' do
      def alt(letter) = key("Key#{letter}", 8)
      def at = suite.kb_now.slice(:part, :key)
      def keys = suite.kb_keymap([]).select { |k| k[:state] == 8 }.map { |k| k[:code] }

      it 'gives every module a letter, and only two letters stand for two modules' do
        letters = (suite::L6_IDS - ['prompt']).to_h { |id| [id, suite.kb_letter(id)] }
        expect(letters.values).to all(match(/\A[A-Z]\z/))
        expect(letters.values).not_to include('K')
        expect(letters.values.tally.select { |_, n| n > 1 }).to eq('B' => 3, 'H' => 4, 'Y' => 1 + suite::ESP_CHANNELS.size) # (THOUGHTS and its channels)
        expect(suite.kb_about).to include('C Creatures', 'H Hotbar then Magic hotbar')
      end

      it 'goes straight to the module, and is the page\'s only while the cursor is on' do
        page
        expect(suite.kb_key('KeyC', 8)).to be(false)
        expect(keys).to eq(['KeyK'])
        key('KeyK', 8)
        expect(keys.size).to eq(26)
        alt('C')
        expect(at).to eq(part: 'creatures', key: 'part')
        expect(kb_name).to match(/\ACreatures.*Alt\+C\z/)
        alt('S')
        expect(at).to eq(part: 'story', key: 'part')
        alt('K')
        expect(suite.kb_state).to be_nil
      end

      it 'shows each letter on its module, and none once the cursor is off' do
        page
        badges = -> { of_type('composite').find { |c| c.cid.end_with?('kb_keys') } }
        expect(badges.call).to be_nil
        key('KeyK', 8)
        shown = badges.call.props[:layers].filter_map { |l| l[:text] }
        expect(shown).to match_array((suite.l6_layout[0].keys - ['prompt']).map { |id| suite.kb_letter(id) })
        key('Escape')
        expect(badges.call).to be_nil
      end

      it 'takes turns between two with one letter, a stream of your own among them' do
        rects = { 'buffs' => [0, 0, 200, 150], 'bigshot' => [0, 200, 200, 150], 'cs_u0000a' => [300, 0, 200, 150] }
        allow(suite).to receive(:l6_view).and_return({ rects: rects, names: { 'cs_u0000a' => 'Bank talk' } })
        stops = rects.keys.map { |id| { part: id, key: 'part', kind: :part, x: 0, y: 0, w: 9, h: 9, name: id } }
        suite.kb_start
        went = Array.new(4) do
          i = stops.index { |s| s[:part] == (suite.kb_state[:at] || {})[:part] } || 0
          suite.kb_drawn(i.zero? && suite.kb_state[:at].nil? ? [{ part: 'toolbar', key: 'x', kind: :region }] + stops : stops, i, false)
          suite.kb_key('KeyB', 8)
          suite.kb_state[:at][:part]
        end
        expect(went).to eq(%w[buffs bigshot cs_u0000a buffs])
      end

      it 'opens a module that is behind a tab, and finds one inside a module of your own' do
        allow(suite).to receive(:l6_view).and_return({ rects: { 'story' => [0, 0, 9, 9], 'cp_u0000a' => [9, 9, 9, 9] }, names: { 'cp_u0000a' => 'Mine' },
                                                       tabs: [{ ids: %w[story map], on: 'story' }], panels: { 'cp_u0000a' => { parts: %w[room timers] } } })
        opened = []
        allow(suite).to receive(:tab_select) { |id| opened << id }
        stops = [{ part: 'story', key: 'part', kind: :part }, { part: 'cp_u0000a', key: 'part', kind: :part },
                 { part: 'cp_u0000a', key: 'a', kind: :region, in: 'room' }, { part: 'cp_u0000a', key: 'b', kind: :region, in: 'timers' }]
        suite.kb_start
        suite.kb_drawn(stops, 0, false)
        suite.kb_key('KeyM', 8)
        expect(opened).to eq(['map'])
        expect(suite.kb_state[:at]).to include(part: 'map', key: 'part')
        suite.kb_key('KeyT', 8)
        expect(suite.kb_state[:at]).to include(part: 'cp_u0000a', key: 'b')
      end

      it 'names one that is hidden, and stays where it is' do
        page
        key('KeyK', 8)
        alt('C')
        allow(suite).to receive(:l6_view).and_return({ rects: { 'creatures' => [0, 0, 9, 9] } })
        suite.kb_key('KeyL', 8)
        expect(suite.kb_said[:text]).to eq('Calendar: not on this layout')
        expect(suite.kb_state[:at]).to include(part: 'creatures')
      end

      it 'leaves the cursor\'s own key alone when that is another letter' do
        settings['access-key'] = 'Alt+B'
        expect(suite.kb_letter('buffs')).to eq('K')
        suite.kb_start
        expect(suite.kb_keymap([]).count { |k| k[:code] == 'KeyB' && k[:state] == 8 }).to eq(1)
      end
    end

    describe 'the map by keyboard' do
      before do
        suite.instance_variable_set(:@map_box, [300, 150, 1200, 900])
        suite.instance_variable_set(:@map_at, [500, 200])
        LodeMap.instance_variable_set(:@center_rev, 5)
        suite.kb_start
        suite.kb_drawn([{ part: 'map', key: 'part', kind: :part, scroll: 'map' }], 0, false)
      end

      after do
        %i[@map_box @map_at @map_user_scroll].each { |v| suite.instance_variable_set(v, nil) }
        %i[@center @center_rev @center_point].each { |v| LodeMap.instance_variable_set(v, nil) }
      end

      def middle = LodeMap.instance_variable_get(:@center)[0]

      it 'moves a third of its box a press with Shift and an arrow, and stops at the edge' do
        expect(suite.kb_keymap([])).to include({ code: 'ArrowLeft', state: 1 }, { code: 'PageDown', state: 0 }, { code: 'Home', state: 1 })
        suite.kb_key('ArrowRight', 1)
        expect(middle).to eq([600 + 150, 200 + 75])
        suite.kb_key('PageDown', 0)
        expect(middle).to eq([600 + 150, 250 + 75])
        10.times { suite.kb_key('ArrowUp', 1) }
        10.times { suite.kb_key('ArrowRight', 1) }
        expect(middle).to eq([900 + 150, 75])
      end

      it 'goes back to your room with Shift+Home' do
        allow(LodeMap).to receive(:marker_room).and_return(double(image_coords: [10, 20, 30, 40]))
        suite.kb_key('Home', 1)
        expect(LodeMap.instance_variable_get(:@center_point)).to eq([20, 30])
      end

      it 'goes back to the map your room is on with Shift+Home, when you had picked another' do
        was = LodeMap.map
        allow(LodeMap).to receive(:marker_room).and_return(double(image: 'town.png', image_coords: [10, 20, 30, 40]))
        LodeMap.instance_variable_set(:@map, 'town.png')
        LodeMap.handle([:map, :menu, :map, 'wilds.png'])
        expect(LodeMap.map).to eq('wilds.png')
        suite.kb_key('Home', 1)
        expect(LodeMap.map).to eq('town.png')
        expect(LodeMap.instance_variable_get(:@center_point)).to eq([20, 30]) # the room's spot on its own map
      ensure
        LodeMap.instance_variable_set(:@map, was)
        LodeMap.instance_variable_set(:@center_wanted, false)
      end

      it 'has the same keys in the map\'s own window, unless a macro has them' do
        expect(suite.map_keymap([]).map { |k| k[:code] }).to match_array(%w[ArrowLeft ArrowRight ArrowUp ArrowDown Home])
        allow(suite).to receive(:macro_has?) { |k| k == ['ArrowLeft', 1] }
        expect(suite.map_key?('ArrowLeft', 1)).to be(false)
        expect(suite.map_key?('ArrowRight', 1)).to be(true)
        LodeMap.handle([:map, :key, 'ArrowRight'])
        expect(middle).to eq([600 + 150, 275])
      end
    end

    describe 'names and dialogs' do
      it 'names every button and field' do
        page
        expect(regions.select { |r| r[:activates] && r[:label].to_s.strip.empty? }).to be_empty
        expect(of_type('text_input').map { |f| f.props[:a11y_label] || f.props[:label] }).to all(match(/\w/))
      end

      it 'names the field of every small box too, not by its placeholder alone' do
        bare = Dir[File.join(LodeSpec::FILES_DIR, '**', '*.rb')].flat_map do |file|
          File.read(file, encoding: 'UTF-8').scan(/(?<![\w:'])(?:text_input|textarea)(\((?:[^()]|\g<1>)*\))/).flatten.reject { |call| call.include?('label:') }
        end
        expect(bare).to be_empty
      end

      it 'starts a name with the words drawn, and says what is on' do
        expect(suite.spoken_tip('A+', 'Larger text')).to eq('A+: Larger text')
        expect(suite.spoken_tip('SPAM', 'Hides combat spam', 'on')).to eq('SPAM, on: Hides combat spam')
        expect(suite.spoken_tip('KILL', 'Kill it')).to eq('KILL it').or eq('Kill it')
        expect(suite.spoken_tip('SPAM', 'SPAM filter: on', 'on')).to eq('SPAM filter: on')
      end

      it 'shuts off the page behind a dialog and focuses its first control' do
        page
        expect(of_type('overlay').select { |c| c.props[:disabled] }).to be_empty
        suite.dialog_open('settings')
        page
        expect(of_type('overlay').count { |c| c.props[:disabled] }).to be >= 2
        box = of_type('group').find { |c| c.props[:a11y_role].to_s == 'dialog' }
        expect(box.props[:a11y_label]).to match(/settings/i)
        target = @tree.each.find { |c| c.cid == facility(:focus) }
        expect(target.type.to_s).not_to eq('composite')
        expect(target.cid).to start_with(box.cid)
      end
    end

    describe 'a part behind another tab, on the simple page' do
      it 'is read when it is open there, and is not taken for one that shows' do
        was = suite.settings.dup
        parts = %w[battle hotbar hotmagic hotfav inventory calendar bigshot rt]
        parts.each do |id|
          tabs = { id => [20, 20, 600, 240, true], 'room' => [20, 20, 600, 240, true], 'tabs' => [{ 'ids' => ['room', id], 'host' => 'room', 'on' => 'room' }] }
          suite.settings.merge!('design' => 'l6', 'l6' => tabs, 'simple-page' => true, 'simple-open' => [id])
          view = suite.l6_view
          expect([suite.part_read?(view, id), suite.part_shown?(view, id)]).to eq([true, false]), id
          suite.settings['simple-open'] = []
          expect(suite.part_read?(view, id)).to be(false), id
          suite.settings.merge!('simple-open' => [id], 'simple-page' => false)
          expect(suite.part_read?(view, id)).to be(false), id
          suite.settings['simple-page'] = true
          expect(suite.part_read?({ rects: {} }, id)).to be(false), id # not on the layout at all
        end
      ensure
        suite.settings.replace(was)
      end

      it 'has what is on it: the fight, the spells, the calendar and the rest' do
        kept = %i[@cal_model @cal_model_key @cal_shown @cal_sections @bigshot_shown @hot_shared @hot_fav_on].to_h { |name| [name, suite.instance_variable_get(name)] }
        allow(suite).to receive(:part_shown?).and_return(false)
        allow(suite).to receive_messages(hot_added: [], hot_own: {}, inv_feed: nil, bigshot_scripts: [nil, nil], bigshot_profiles: [], bigshot_current: '', cal_load!: nil, cal_build: { lines: [] },
                                         hot_targets: [nil, nil], hot_row_state: {}, rt_gauge: {}, hot_move_groups: [], hot_key_names: {}, hot_moves_known: [], hot_known: [])
        stub_const('Stats', double(prof: 'None'))
        stub_const('XMLData', double(roundtime_end: 0, cast_roundtime_end: 0, room_count: 1, game: 'GSIV'))
        states = %w[battle hotbar hotmagic hotfav inventory calendar bigshot rt]
        call = ->(id) { id == 'battle' ? suite.battle_state({}, {}) : suite.public_send("#{id}_state", {}) }
        allow(suite).to receive(:part_read?).and_return(false)
        expect(states.map(&call)).to all(be_nil)
        allow(suite).to receive(:part_read?).and_return(true)
        expect(states.reject(&call)).to be_empty
      ensure
        kept.each { |name, value| suite.instance_variable_set(name, value) }
      end
    end

    describe 'the simple page' do
      it 'is one column of headings, text and buttons, at any width and text size' do
        [320, 480, 900, 1920].product([0.75, 1.0, 2.0]).each do |w, font|
          page(simple: true, window: [w, 640], font: font, simple_open: suite::SIMPLE_ORDER)
          grids = of_type('grid').map { |g| g.props[:cols] }
          expect(grids).to all(eq(1)), "#{w} #{font}" if w == 320
          expect(of_type('text').count { |t| t.props[:a11y_role].to_s == 'heading' }).to be > 10
          expect(of_type('composite')).to be_empty
        end
      end

      it 'has the creatures, the ways out and the wounds as buttons that do what the drawing does' do
        page(simple: true)
        names = of_type('button').map { |b| b.props[:a11y_label] || b.props[:label] }
        expect(names).to include(a_string_matching(/cave troll/), a_string_matching(/north/), a_string_matching(/head: wound 2. Tend/))
        expect(names.map(&:strip)).to all(match(/[a-z]/i))
      end

      it 'gives every button its own key and name, a repeated mark the name of its row' do
        item = ->(name, key, row) { [:button, name, name, key, [:region, key], row] }
        named = suite.simple_apart([item.('Fire', 'a', true), item.('Hide', 'x1', false), item.('Ice', 'b', true), item.('Hide', 'x2', false), item.('Ice', 'c', true)])
        expect(named.map { |it| it[2] }).to eq(['Fire', 'Hide: Fire', 'Ice', 'Hide: Ice', 'Ice'])
        region = ->(x) { { kind: :region, key: 'same', label: "Row #{x}", activates: true, x1: x, y1: 0, x2: x + 5, y2: 5 } }
        expect(suite.simple_layers_read([region.(0), region.(10)]).map { |it| it[3] }).to eq(%w[same same.2])
      end

      it 'reads a name cut to fit from its tip, and skips words drawn twice' do
        layers = [{ kind: :region, key: 't', label: 'target a black valravn', activates: true, x1: 0, y1: 0, x2: 50, y2: 10 },
                  { kind: :label, text: 'a black va..', x: 0, y: 0, w: 40, h: 10 }, { kind: :label, text: '230', x: 42, y: 0, w: 5, h: 10 },
                  { kind: :region, key: 'f', label: 'EMPATH: click to fold', activates: true, x1: 0, y1: 20, x2: 5, y2: 30 },
                  { kind: :label, text: 'EMPATH', x: 10, y: 20, w: 40, h: 10 }]
        expect(suite.simple_layers_read(layers).map { |it| it[1] }).to eq(['target a black valravn', 'EMPATH: click to fold'])
      end

      it 'is switched by *lode simple, and remembers what is open' do
        expect(suite.simple?).to be(false)
        suite.handle_region('design_simple')
        expect(suite.simple?).to be(true)
        suite.simple_handle([:simple, :toggle, 'bars'])
        suite.simple_handle([:simple, :toggle, 'timers'])
        expect(suite.simple_open).to include('timers', 'rt')
        expect(suite.simple_open).not_to include('bars')
        suite.handle_region('design_simple')
        expect(suite.simple?).to be(false)
        expect('*lode simple').to match(suite::SIMPLE_CMD)
      end

      it 'keeps the story, the command line and the focus when the disarm box opens by itself' do
        boxed = { disarm_box: [{ item: 'a steel broadsword', room: 1, where: 'A Clearing (1)', ago: 'just now' }] }
        page(simple: true, **boxed)
        expect(@tree.each.map(&:cid).grep(/da_box/)).not_to be_empty
        expect(facility(:focus)).to match(/cmd_/)
        expect(of_type('button').map { |b| b.props[:label] }).to include('Go', 'Full window')
      end

      it 'opens the item a button was drawn for, wherever its row is by then' do
        rows = [[0, 0, 9, 9, { kind: :item, id: '7', name: 'a ruby' }], [0, 9, 9, 18, { kind: :item, id: '8', name: 'a pearl' }]]
        suite.instance_variable_set(:@inv_drawn, rows)
        picked = []
        allow(suite).to receive(:inv_click) { |row, *| picked << row[:name] }
        mark = suite.inv_mark(rows[0].last)
        suite.instance_variable_set(:@inv_drawn, [rows[1][0, 4] + [rows[0].last], rows[0][0, 4] + [rows[1].last]])
        suite.simple_handle([:simple, :inv, mark])
        suite.instance_variable_set(:@inv_drawn, [rows[1]])
        suite.simple_handle([:simple, :inv, mark])
        expect(picked).to eq(['a ruby'])
      ensure
        suite.instance_variable_set(:@inv_drawn, nil)
      end

      it 'says how much of a very long list it left out' do
        many = Array.new(260) { |i| [:button, "b#{i}", "b#{i}", "k#{i}", [:region, "k#{i}"]] }
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'x', title: 'x')
        q = events
        tb.stack(key: 's') { LodeSpec.suite.simple_items(self, 'x', many, q, 900) }
        drawn = tb.build.each.to_a
        expect(drawn.count { |c| c.type.to_s == 'button' }).to eq(suite::SIMPLE_MAX)
        expect(drawn.map { |c| c.props[:content].to_s }).to include(a_string_matching(/\AAnd 60 more/))
      end

      it 'has the map in words: the room, its ways out and where each leads' do
        there = ->(id, title, image = 'a.png') { double(id: id, title: [title], image: image) }
        proc_way = Struct.new(:code) { def _dump = code }
        here = double(id: 5, title: ['[Town Square]'], image: 'a.png',
                      wayto: { '9' => 'go gate', '7' => 'north', '8' => proc_way.new('fput "event transport ta\'vaalor"'), '6' => proc_way.new('move "climb wall"; waitrt?') })
        rooms = { 9 => there.(9, '[Bank]', 'b.png'), 7 => there.(7, '[North Road]'), 8 => there.(8, '[Far]'), 6 => there.(6, '[Wall]') }
        stub_const('Room', Module.new.tap { |m| m.define_singleton_method(:[]) { |id| rooms[id] }; m.define_singleton_method(:current) { here } })
        LodeMap.instance_variable_set(:@fake_room, nil)
        LodeMap.instance_variable_set(:@ways, nil)
        allow(LodeMap).to receive_messages(map_name: 'The Town', notes: { '5' => 'good hunting' }, exit_map: nil)
        words = LodeMap.words
        expect(words).to include(room: 5, title: 'Town Square', found: false, note: 'good hunting')
        expect(words[:ways]).to eq([[7, 'north', 'North Road'], [9, 'go gate', 'Bank, on another map'], [6, 'climb wall', 'Wall']])
        page(simple: true, simple_open: ['map'], map_words: words)
        expect(of_type('text').map { |t| t.props[:content] }).to include('You are here: Town Square, room 5, on the map The Town', 'Your note: good hunting')
        button = of_type('button').find { |b| b.props[:label] == 'go gate: Bank, on another map' }
        @tb.bindings.find { |(cid, event), _| cid == button.cid && event.to_s == 'activate' }.last.call(Struct.new(:payload).new({}))
        walked = []
        allow(LodeMap).to receive(:start_script) { |*a| walked << a }
        suite.simple_handle(events.pop)
        expect(walked).to eq([['go2', ['9', '_disable_confirm_']]])
      ensure
        LodeMap.instance_variable_set(:@ways, nil)
      end

      it 'gives the map\'s find box the focus, and the page the rest' do
        page(simple: true, simple_open: ['map'], map_words: { room: 5, title: 'X', ways: [], dialog: { kind: :find, rev: 3 } })
        expect(facility(:focus)).to match(/find_q3/)
        expect(of_type('text_input').map(&:cid).grep(/cmd_/)).not_to be_empty
      end

      it 'leaves Up and Down to the map\'s note and Find boxes while one is open' do
        allow(suite).to receive(:macro_keys?).and_return(true)
        arrows = -> { facility(:keymap).map { |k| k[:code] } & %w[ArrowUp ArrowDown] }
        page(simple: true, simple_open: ['map'], map_words: { room: 5, title: 'X', ways: [] })
        expect(arrows.call).to eq(%w[ArrowUp ArrowDown]) # the command line's: they recall what was typed
        %i[note find].each do |kind|
          page(simple: true, simple_open: ['map'], map_words: { room: 5, title: 'X', ways: [], dialog: { kind: kind, rev: 3 } })
          expect(arrows.call).to eq([]), kind.to_s
        end
      end

      it 'has a module\'s right-click menu as buttons, without what only the drawing needs' do
        page(simple: true)
        labels = -> { of_type('button').map { |b| b.props[:label] } }
        expect(labels.call).to include('Creatures options')
        expect(labels.call.grep(/health as/i)).to be_empty
        suite.settings['simple-page'] = true
        suite.simple_handle([:simple, :options, 'creatures'])
        page(simple: true, simple_menu: suite.simple_menu_state)
        expect(labels.call).to include('Creatures options: close', 'Hide this module', a_string_matching(/\ASettings: Creatures/i))
        expect(labels.call.grep(/: (on|off)\z/)).not_to be_empty
        expect(labels.call.grep(/Text style|Background color|icons/)).to be_empty
        hide = of_type('button').find { |b| b.props[:label] == 'Hide this module' }
        @tb.bindings.find { |(cid, event), _| cid == hide.cid && event.to_s == 'activate' }.last.call(Struct.new(:payload).new({}))
        expect(events.pop).to eq([:dialog, :part_hide, 'creatures'])
        suite.simple_handle([:simple, :options, 'creatures'])
        expect(suite.simple_menu_state).to be_nil
      end

      it 'opens the options of one hotbar button, and of a container' do
        items = [[:button, 'KILL', 'KILL', 'hot_kill', [:region, 'hot_kill']], [:button, 'EMPATH', 'EMPATH', 'hot_c_11', [:region, 'hot_c_11']]]
        expect(suite.simple_item_menus(events, 'hotbar', items, nil).map { |it| it[2] || it[1] }).to eq(['Options of one button', 'Options: KILL'])
        box = [[:button, 'a sack', 'a sack', 'inv_r_1', [:simple, :inv, { kind: :box, id: '7' }]], [:button, 'a gem', 'a gem', 'inv_r_2', [:simple, :inv, { kind: :item, id: '8' }]]]
        menu = suite.simple_item_menus(events, 'inventory', box, nil)
        expect(menu.map { |it| it[2] || it[1] }).to eq(['Menu of a container', 'Options: a sack'])
        menu.last.last.call
        rows = [[0, 0, 9, 9, { kind: :box, id: '7', name: 'a sack' }]]
        suite.instance_variable_set(:@inv_drawn, rows)
        clicked = []
        allow(suite).to receive(:inv_click) { |row, *| clicked << row[:toggle] }
        suite.simple_handle(events.pop)
        expect(clicked).to eq([nil])
        hot = { rev: -1, part: 'hotbar', region: 'hot_kill', name: 'KILL', bar: 'hotbar', pos: [0, 0] }
        said = suite.simple_menu_items({}, spec.art, events, 'hotbar', { part: 'hotbar', region: 'hot_kill', hot: hot }, 'hot_kill').map { |it| it[2] || it[1] }
        expect(said).to include('Options of KILL', 'Customize KILL', 'Add to favorites', 'Remove from the bar')
        expect(said.grep(/whole bar/)).to be_empty
      ensure
        suite.instance_variable_set(:@inv_drawn, nil)
      end

      it 'lists the hidden modules, each to bring back' do
        v = { rects: { 'room' => [0, 0, 100, 100] }, hidden: %w[compass map story] }
        page(simple: true, l6: v)
        expect(of_type('button').map { |b| b.props[:label] }).to include('List the hidden modules (1)')
        page(simple: true, l6: v, simple_open: ['hidden'])
        expect(of_type('button').map { |b| b.props[:label] }).to include('Bring back Compass')
      end

      it 'gives a dialog the whole page, and leaves Tab to the browser' do
        allow(suite).to receive(:macro_keys?).and_return(true)
        page(simple: true)
        expect(facility(:focus)).to match(/cmd_/)
        expect(facility(:keymap).map { |k| k[:code] }).not_to include('Tab')
        page
        expect(facility(:keymap).map { |k| k[:code] }).to include('Tab')
        suite.dialog_open('settings')
        page(simple: true)
        expect(of_type('group').map { |g| g.props[:a11y_role].to_s }).to include('dialog')
        expect(of_type('text_input').map { |f| f.cid }.grep(/cmd_/)).to be_empty
      end
    end
  end

  describe 'a phylactery in BATTLE' do
    let(:base) { 'gnarled_bone_phylactery' }
    let(:arts) { ['', '_2', '_3', '_4'].to_h { |e| ["#{base}#{e}", ["#{base}#{e}.png", 198, 196]] } }
    let(:events) { [] }
    let(:link) { '<a exist="77" noun="phylactery">gnarled bone phylactery</a>' }
    let(:relic_state) { %i[@relics @relic_of @relic_falls @relic_met] }
    let(:loot) { [Struct.new(:id, :noun, :name).new('77', 'phylactery', 'ancient gnarled bone phylactery')] }
    let(:blow) { "As you strike at the #{link} with your <a exist=\"5\" noun=\"mace\">somnis spiked mace</a>, a crimson barrier appears around the object to absorb the blow.  The barrier appears to falter moderately" }

    before do
      allow(suite::BattleArt).to receive(:all).and_return(arts)
      stub_const('GameObj', double(loot: loot))
      allow(suite).to receive(:relic_room).and_return(4)
      allow(suite).to receive(:battle_now) { @now }
      @now = 1_000
      relic_state.each { |name| suite.instance_variable_set(name, nil) }
    end

    after { relic_state.each { |name| suite.instance_variable_set(name, nil) } }

    def stage = suite.relics_now.map { |one| one[:art] }

    it 'changes with each blow, shows the break for a moment, and is gone' do
      expect(stage).to eq([base])
      seen = 3.times.map { suite.relic_hear("#{blow}.\r\n", events).then { stage } }
      expect(seen).to eq([["#{base}_2"], ["#{base}_3"], ["#{base}_3"]])
      suite.relic_hear("#{blow}, then fades away entirely.\r\nAn #{link} begins to crack, then crumbles completely with a flash of crimson flame.\r\n", events)
      loot.clear
      expect(stage).to eq(["#{base}_4"])
      expect(events.uniq).to eq([[:battle]])
      @now += 1_500
      expect(stage).to eq([])
    end

    it 'does not bring a broken one along to another room, or back while the game still lists it' do
      suite.relic_hear("#{blow}, then fades away entirely.\n", events)
      allow(suite).to receive(:relic_room).and_return(5)
      expect(stage).to eq([])
    end

    describe 'its countdown' do
      let(:fall) { "Flames flare within the <pushBold/><a exist=\"7\" noun=\"lich\">infernal lich's</a><popBold/> eyes as he grasps at the #{link} hanging around his neck and collapses to the ground." }

      def rises = suite.relics_now.map { |one| one[:rises] }

      it 'runs from the fall until the lich would rise, through the blows, and stops when it breaks' do
        suite.relic_hear(fall, events)
        seen = [0, 1_000, 29_500, 30_499].map { |ms| (@now = 1_000 + ms) && rises }
        expect(seen).to eq([[31], [30], [1], [1]])
        @now = 31_500
        expect(rises).to eq([nil])
        @now = 5_000
        suite.relic_hear(blow, events)
        expect([stage, rises]).to eq([["#{base}_2"], [27]])
        suite.relic_hear("#{blow}, then fades away entirely.", events)
        expect(rises).to eq([nil])
      end

      it 'starts over, and whole, with a second fall, and has no number for a fall that was not seen' do
        suite.relic_hear(blow, events)
        expect(rises).to eq([nil])
        suite.relic_hear(fall, events)
        expect([stage, rises]).to eq([[base], [31]])
      end

      it 'is under the picture, in gold for the last ten seconds' do
        allow(suite).to receive(:part_read?).and_return(true)
        suite.relic_hear(fall, events)
        looks = [1_000, 21_500].map do |now|
          @now = now
          layers = suite.l6_part_layers('battle', { battle: suite.battle_state({}, { list: [] }) }, spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png'), 600, 200)
          layers.find { |ly| ly[:text].to_s.start_with?('rises') }.values_at(:text, :foreground)
        end
        expect(looks).to eq([['rises in 31s', suite::VALUE], ['rises in 10s', suite::GOLD]])
      end
    end

    it 'is whole again once the lich has risen with it' do
      2.times { suite.relic_hear(blow, events) }
      expect(stage).to eq(["#{base}_3"])
      suite.relic_hear("An #{link} shudders and moves seemingly of its own volition toward the chest of an infernal lich.", events)
      expect(stage).to eq([base])
    end

    it 'counts a frostborne lich the same, and the blows of someone else' do
      suite.relic_hear("A sheen of ice forms a glossy rime over each of the frostborne lich's eyes as he grasps at the #{link} hanging around his neck and collapses to the floor.", events)
      expect(suite.relics_now.map { |one| one[:rises] }).to eq([31])
      blue = blow.sub('a crimson barrier', 'a crystal blue barrier')
      suite.relic_hear(blue, events)
      suite.relic_hear("As Someone strikes mightily at the #{link} with his sledgehammer, a crystal blue barrier appears around the object to absorb the blow.  The barrier appears to falter substantially.", events)
      expect(stage).to eq(["#{base}_3"])
      suite.relic_hear("An #{link} begins to crack, then crumbles completely with a pulse of crystal blue light.", events)
      expect(stage).to eq(["#{base}_4"])
    end

    it 'counts nothing for a bare hand, a list of the room, or its rattling by a corpse' do
      ["You move to strike at the #{link} with your bare hand, but are deflected by some unseen force!", "You also see an #{link}.", "The #{link} near a frostborne lich rattles as the corpse suddenly becomes encased in ice, driving you back!"].each { |line| suite.relic_hear(line, events) }
      expect([stage, events]).to eq([[base], []])
    end

    it 'keeps the sizes of what a creature brings along, next to it, in a wide place and a narrow one' do
      template = Struct.new(:name, :height, :max_hp)
      known = { 'lich' => template.new('lich', nil, 238), 'treekin druid' => template.new('treekin druid', 8, 400), 'darkly inked fetish master' => template.new('darkly inked fetish master', 4, 238),
                'kobold' => template.new('kobold', 3, 40), 'big ugly kobold' => template.new('big ugly kobold', 4, 50) }
      stub_const('Lich::Gemstone::CreatureTemplate', known)
      sizes = { 'lich' => [347, 360], 'treekin_druid' => [347, 360], 'darkly_inked_fetish_master' => [320, 360], 'treekin_sapling' => [360, 329], 'wooden_doll' => [250, 298], base => [198, 196], "#{base}_2" => [198, 196],
                'kobold' => [258, 360], 'big_ugly_kobold' => [336, 360] }
      allow(suite::BattleArt).to receive(:all).and_return(sizes.to_h { |art, size| [art, ["#{art}.png", *size]] })
      tall = lambda do |name, wide|
        art = suite::BattleArt.find(name)
        suite.battle_picture([], { prefix: '' }, { art: art, **suite.battle_size(art, known[name]) }, { w: wide, tall: 400, floor: 400, top: 0, px: 20 }, wide / 2)[0][3]
      end
      pairs = [['rotting wooden doll', 'darkly inked fetish master'], ['treekin sapling', 'treekin druid'], [base, 'lich'], ["#{base}_2", 'lich'], ['kobold', 'big ugly kobold']]
      shares = [600, 200].map { |wide| pairs.map { |name, by| (tall[name, wide] / tall[by, wide].to_f).round(2) } }
      expect(shares).to eq([[0.5, 0.75, 0.44, 0.44, 0.9]] * 2)
    end

    it 'is drawn among the creatures, with its state in the tip, and a click does nothing' do
      suite.relic_hear(blow, events)
      allow(suite).to receive(:part_read?).and_return(true)
      state = suite.battle_state({}, { list: [] })
      layers = suite.l6_part_layers('battle', { battle: state }, spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png'), 600, 200)
      expect(layers.filter_map { |ly| ly[:src] }).to include("/data/creatures/#{base}_2.png")
      region = layers.find { |ly| ly[:kind] == :region && ly[:key] == 'battle_77' }
      expect(region).to include(label: 'ancient gnarled bone phylactery: smash it before the lich rises again - barrier cracked', activates: false)
    end

    it 'remembers no more than twenty, and its broken pictures are not creatures of the test' do
      25.times { |i| suite.relic_hear(blow.sub('exist="77"', "exist=\"#{100 + i}\""), events) }
      expect(suite.instance_variable_get(:@relics).keys).to eq((105..124).map(&:to_s))
      expect(suite.battle_test_arts).to eq([base])
    end

    it 'is not taken for a phylactery a player put down' do
      loot << Struct.new(:id, :noun, :name).new('90', 'phylactery', 'rune-inscribed phylactery')
      suite.relic_hear('As you strike at the <a exist="90" noun="phylactery">rune-inscribed phylactery</a> with your mace, a crimson barrier appears around the object to absorb the blow.', events)
      expect([suite.relics_now.map { |one| one[:id] }, stage, events]).to eq([['77'], [base], []])
    end

    it 'forgets the blows of one left in another room once its lich has risen, and keeps them on a step out and back' do
      fall = "Flames flare within the infernal lich's eyes as he grasps at the #{link} hanging around his neck and collapses to the ground."
      suite.relic_hear(fall, events)
      2.times { suite.relic_hear(blow, events) }
      gone = loot.dup
      loot.clear
      allow(suite).to receive(:relic_room).and_return(5)
      @now += 10_000
      expect(stage).to eq([])
      loot.replace(gone)
      allow(suite).to receive(:relic_room).and_return(6)
      expect(suite.relics_now.map { |one| one.values_at(:art, :rises) }).to eq([["#{base}_3", 21]])
      # Away while the lich rises: it is another fight when the same phylactery lies there again.
      loot.clear
      allow(suite).to receive(:relic_room).and_return(7)
      @now = 1_000 + 30_501
      expect(stage).to eq([])
      loot.replace(gone)
      allow(suite).to receive(:relic_room).and_return(8)
      expect(suite.relics_now.map { |one| one.values_at(:art, :rises) }).to eq([[base, nil]])
    end

    describe 'of a lich that fell without grasping at it' do
      let(:his) { '<pushBold/><a exist="7" noun="lich">his</a><popBold/>' }
      let(:bare) { "A sheen of ice forms a glossy rime over each of the <pushBold/><a exist=\"7\" noun=\"lich\">frostborne lich's</a><popBold/> eyes as <pushBold/><a exist=\"7\" noun=\"lich\">he</a><popBold/> collapses to the floor." }
      let(:mine) { loot.first }

      def counts = suite.relics_now.map { |one| one.values_at(:id, :art, :rises) }

      it 'counts down when the lich was seen arriving with it, and again when it rose with it' do
        own = mine
        loot.clear
        suite.relic_hear("<pushBold/>A <a exist=\"7\" noun=\"lich\">frostborne lich</a><popBold/> steps forth, an <a exist=\"77\" noun=\"phylactery\">ancient gnarled bone phylactery</a> hanging around #{his} neck.", events)
        expect(counts).to eq([])
        suite.relic_hear(bare, events)
        @now += 4_000 # known to be this lich's: it need not come to the ground at once
        loot << own
        expect(counts).to eq([['77', base, 27]])
        suite.relic_hear(blow, events)
        suite.relic_hear("An #{link} shudders and moves seemingly of its own volition toward the chest of <pushBold/>a <a exist=\"7\" noun=\"lich\">frostborne lich</a><popBold/>.", events)
        @now += 60_000
        suite.relic_hear(bare.sub('floor', 'ground'), events)
        expect(counts).to eq([['77', base, 31]])
      end

      it 'counts down for the one that comes to the ground with the fall when nothing said whose it was, not for one that lay there' do
        own = mine
        loot.replace([Struct.new(:id, :noun, :name).new('60', 'phylactery', 'ancient gnarled bone phylactery')])
        expect(counts).to eq([['60', base, nil]])
        @now += 10_000
        suite.relic_hear(bare, events)
        expect(events).to eq([[:battle]])
        @now += 200
        expect(counts).to eq([['60', base, nil]])
        @now += 200
        loot << own
        expect(counts).to eq([['60', base, nil], ['77', base, 31]])
        @now += 5_000
        expect(counts).to eq([['60', base, nil], ['77', base, 26]])
      end

      it 'counts down when the room listed it just before the line of the fall' do
        expect(counts).to eq([['77', base, nil]])
        @now += 300
        suite.relic_hear(bare, events)
        expect(counts).to eq([['77', base, 31]])
      end

      it 'gives the fall up when no phylactery comes, and hears nothing in the death of anything else' do
        own = mine
        loot.clear
        suite.relic_hear(bare, events)
        @now += 3_001
        loot << own
        expect(counts).to eq([['77', base, nil]])
        events.clear
        suite.relic_hear('The light fades from the <pushBold/><a exist="9" noun="troll">cave troll\'s</a><popBold/> eyes as <pushBold/><a exist="9" noun="troll">he</a><popBold/> collapses to the floor.', events)
        suite.relic_hear('<pushBold/>A <a exist="7" noun="lich">frostborne lich</a><popBold/> collapses to the floor, stunned.', events)
        expect([counts, events]).to eq([[['77', base, nil]], []])
      end
    end

    describe 'where there is little room' do
      let(:src) { spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png') }
      let(:fall) { "Flames flare within the infernal lich's eyes as he grasps at the #{link} hanging around his neck and collapses to the ground." }

      def foe(id) = { id: id, name: 'infernal lich', full: 'infernal lich', noun: 'lich', art: nil, grow: 1.0, statuses: [], badges: [], badge_lich: [], hp: [200, 238], target: false, dead: false }
      def drawn(others, wide) = suite.l6_part_layers('battle', { battle: { list: Array.new(others) { |i| foe("c#{i}") } + suite.relics_now, hits: {}, names: true, health: 'numbers' } }, src, wide, 200)
      def said(layers) = layers.filter_map { |ly| ly[:text] if ly[:kind] == :label && ly[:text].to_s.match?(/\d+s\z/) }

      it 'keeps the seconds whole in the narrowest place, and has them in the tip' do
        suite.relic_hear(fall, events)
        seen = [[1_000, 31], [21_500, 10], [30_500, 1]].map do |now, secs|
          @now = now
          [0, 5, 6, 8].map { |others| said(drawn(others, 600)) }.tap { |texts| expect(texts.flatten).to all(end_with("#{secs}s")) }
        end
        expect(seen.first).to eq([['rises in 31s'], ['rises in 31s'], ['in 31s'], ['in 31s']])
        expect(seen.flatten.grep(/\.\./)).to eq([])
        @now = 21_500
        tip = drawn(8, 600).find { |ly| ly[:kind] == :region && ly[:key] == 'battle_77' }[:label]
        expect(tip).to eq('ancient gnarled bone phylactery: smash it before the lich rises again, in 10 seconds - whole')
        expect(suite.with_font(1.5) { [5, 8].map { |others| said(drawn(others, 600)) } }).to eq([['in 10s'], ['10s']])
        expect(suite.battle_rises(31, 10)).to eq('31s')
        read = suite.simple_read('battle', spec.fresh_model(battle: { list: suite.relics_now, hits: {}, names: true, health: 'numbers' }), src)
        expect(read.map(&:last).join.scan(/\d+ ?s/)).to eq(['10s']) # said once there
      end

      it 'is never the one left out when there are more creatures than places' do
        suite.relic_hear(fall, events)
        [[600, 9], [400, 6]].each do |wide, places|
          layers = drawn(12, wide)
          keys = layers.filter_map { |ly| ly[:key].to_s if ly[:kind] == :region && ly[:key].to_s.match?(/\A(tgt_c|battle_)/) }
          expect(keys).to eq(Array.new(places - 1) { |i| "tgt_c#{i}" } + ['battle_77'])
          expect(layers.filter_map { |ly| ly[:text] }).to include("+#{13 - places} more")
          expect(said(layers).size).to eq(1)
        end
        list = %w[a b c d].map { |id| { id: id } } + [{ id: 'p', relic: true }, { id: 'e' }, { id: 'q', relic: true }]
        expect([2, 3, 5, 7].map { |shown| suite.battle_drawn(list, shown).map { |cr| cr[:id] }.join }).to eq(%w[pq apq abcpq abcdpeq])
      end
    end

    describe 'heard through Lich\'s hooks' do
      # Lich's own registry and dispatch, read from the checkout into a module of this example.
      let(:hooks) do
        space = Module.new
        %w[hook_registry script_death downstreamhook].each do |file|
          space.module_eval(read_lich5_source("lib/common/#{file}.rb").gsub(/^require_relative .*\n/, ''), "lich-5/lib/common/#{file}.rb")
        end
        space::Lich::Common::DownstreamHook
      end
      let(:filters) { ::LodeFilters }
      let(:shown) { { l6: { rects: { 'battle' => [0, 0, 600, 200] } } } }
      let(:hidden) { { l6: { rects: { 'room' => [0, 0, 300, 200] } } } }
      let(:lich) { '<pushBold/>a <a exist="7" noun="lich">infernal lich</a><popBold/>' }
      let(:fall) { "Flames flare within the <pushBold/><a exist=\"7\" noun=\"lich\">infernal lich's</a><popBold/> eyes as <pushBold/><a exist=\"7\" noun=\"lich\">he</a><popBold/> grasps at the #{link} hanging around <pushBold/><a exist=\"7\" noun=\"lich\">his</a><popBold/> neck and collapses to the ground." }
      let(:fight) { ["You swing a mace at #{lich}!", '  AS: +853 vs DS: +654 with AvD: +36 + d100 roll: +12 = +247', '   ... and hit for 102 points of damage!', fall, 'Roundtime: 5 sec.', '<prompt time="1798062238">&gt;</prompt>'] }
      # What Lich's combat definitions say of these lines (as in the COMBAT filter's examples).
      let(:families) do
        [[:resolution, ->(line) { line =~ /\A\s+AS: / }], [:damage, ->(line) { (n = line[/(\d+) points? of damage/, 1]) && { damage: n.to_i } }],
         [:attack, ->(line) { { name: :attack, target: { id: 7 } } if line.start_with?('You swing') }]]
      end
      let(:kept) { %i[@own_filters @filters_failed @relic_heard @battle_heard @acts_heard @acts @act] }

      around do |example|
        was = %i[filter_spam combat_filter_mode flare_filter_mode flare_patterns].to_h { |name| [name, filters.public_send(name)] }
        saved = kept.to_h { |name| [name, suite.instance_variable_get(name)] }
        model = suite.model
        asked = suite.settings.slice('battle-doll', 'battle-doll-actions')
        suite.settings['battle-doll-actions'] = '0' # (the lines of your actions listen too: an example asks for them)
        kept.each { |name| suite.instance_variable_set(name, nil) }
        example.run
      ensure
        was.each { |name, value| filters.public_send("#{name}=", value) }
        saved.each { |name, value| suite.instance_variable_set(name, value) }
        suite.model = model
        %w[battle-doll battle-doll-actions].each { |key| asked.key?(key) ? suite.settings[key] = asked[key] : suite.settings.delete(key) }
      end

      before do
        stub_const('Script', double(current: nil))
        stub_const('DownstreamHook', hooks)
        stub_const('Char', Module.new.tap { |m| m.define_singleton_method(:name) { 'Tester' } })
        hide_const('Lich::Gemstone::Combat::Tracker') if defined?(Lich::Gemstone::Combat::Tracker)
        allow(filters).to receive(:load_settings!)
        allow(filters).to receive(:combat_families).and_return(families)
        allow(filters).to receive(:respond)
        filters.flare_patterns = []
        filters.flare_filter_mode = 'off'
        filters.filter_spam = false
        suite.model = shown
      end

      # LODE's start, and then BATTLE coming up: the order the two hooks are added in.
      def start(mode, battle: true)
        hooks.list.each { |name| hooks.remove(name) }
        %i[@own_filters @relic_heard @relics @acts_heard @acts @act].each { |name| suite.instance_variable_set(name, nil) }
        filters.combat_filter_mode = mode
        suite.filters_tick
        suite.battle_tick(events) if battle
      end

      def sent(lines) = lines.map { |line| hooks.run("#{line}\r\n") }

      it 'hears the lich fall whatever COMBAT hides, and changes nothing of what goes to the page' do
        seen = %w[off all you numbers damage].to_h do |mode|
          start(mode, battle: false)
          alone = sent(fight)
          start(mode)
          expect(hooks.list).to eq([suite::FILTER_HOOK, suite::RELIC_HEARS]) # added in this order, run in the other
          with = sent(fight)
          [mode, [with == alone, with.join.include?('collapses to the'), suite.relics_now.map { |one| one[:rises] }]]
        end
        expect(seen).to eq('off' => [true, true, [31]], 'all' => [true, false, [31]], 'you' => [true, false, [31]], 'numbers' => [true, false, [31]], 'damage' => [true, false, [31]])
      end

      it 'is added ahead of the filters and to end with the script, and is taken away with BATTLE and at the stop' do
        start('all')
        expect(hooks.send(:ordered_hook_names)).to eq([suite::RELIC_HEARS, suite::FILTER_HOOK])
        expect(hooks._hook_persist[suite::RELIC_HEARS]).to be(false)
        suite.model = hidden
        suite.battle_tick(events)
        expect(hooks.list).to eq([suite::FILTER_HOOK])
        suite.model = shown
        suite.battle_tick(events)
        expect(hooks.send(:ordered_hook_names)).to eq([suite::RELIC_HEARS, suite::FILTER_HOOK])
        suite.battle_tick(events) # nothing new: not added a second time
        expect(hooks.list).to eq([suite::FILTER_HOOK, suite::RELIC_HEARS])
        suite.battle_stop
        expect(hooks.list).to eq([suite::FILTER_HOOK])
      end

      it 'hands every line on as it came, also when reading one fails' do
        start('off')
        lines = [fall, "You also see an #{link}.", 'Nothing of it.', '']
        expect(lines.map { |line| hooks.run(line) }).to eq(lines)
        expect(events).to eq([[:battle]])
        allow(suite).to receive(:relic_hear).and_raise(StandardError, 'no')
        expect(lines.map { |line| hooks.run(line) }).to eq(lines)
        expect(hooks.list).to include(suite::RELIC_HEARS) # Lich takes a hook away when it raises
      end

      it 'hears what you did whatever COMBAT hides, ahead of the filters, and hands every line on as it came' do
        suite.settings.merge!('battle-doll' => 'right', 'battle-doll-actions' => '3')
        seen = %w[off all you numbers damage].to_h do |mode|
          start(mode, battle: false)
          alone = sent(fight)
          start(mode)
          names = hooks.send(:ordered_hook_names)
          expect(names.index(suite::ACTS_HEARS)).to be < names.index(suite::FILTER_HOOK)
          expect(hooks._hook_persist[suite::ACTS_HEARS]).to be(false)
          with = sent(fight)
          [mode, [with == alone, with.join.include?('AS: +853'), suite.acts_now.map { |act| act.values_at(:kind, :who, :text, :secs) }]]
        end
        did = [['as', 'lich', '102', 5]]
        expect(seen).to eq('off' => [true, true, did], 'all' => [true, false, did], 'you' => [true, false, did], 'numbers' => [true, true, did], 'damage' => [true, false, did])
        start('off')
        allow(suite).to receive(:acts_hear).and_raise(StandardError, 'no')
        expect(fight.map { |line| hooks.run(line) }).to eq(fight) # an error in here costs no line
        suite.settings['battle-doll-actions'] = '0'
        suite.battle_tick(events)
        expect(hooks.list).not_to include(suite::ACTS_HEARS)
        expect(suite.acts_now).to eq([]) # and what was done is forgotten with it
        suite.settings['battle-doll-actions'] = '3'
        suite.battle_tick(events)
        suite.battle_tick(events)
        expect(hooks.list.count(suite::ACTS_HEARS)).to eq(1)
        suite.battle_stop
        expect(hooks.list).not_to include(suite::ACTS_HEARS)
      end

      it 'listens while BATTLE is only read on the simple page, behind another tab, and no longer than that' do
        tabbed = { l6: { rects: { 'room' => [0, 0, 300, 200] }, tabs: [{ ids: %w[room battle], on: 'room' }] } }
        was = suite.settings.slice('simple-page', 'simple-open')
        start('off', battle: false)
        suite.model = tabbed
        suite.battle_tick(events)
        expect(hooks.list).not_to include(suite::RELIC_HEARS)
        suite.settings.merge!('simple-page' => true, 'simple-open' => %w[battle])
        expect([suite.part_shown?(tabbed[:l6], 'battle'), suite.part_read?(tabbed[:l6], 'battle')]).to eq([false, true])
        suite.battle_tick(events)
        expect(hooks.list).to include(suite::RELIC_HEARS)
        expect(suite.instance_variable_get(:@battle_heard)).not_to be(true) # the combat tracker still goes by shown alone
        sent([fall, blow])
        expect(suite.battle_state(tabbed[:l6], { list: [] })[:list].map { |one| one.values_at(:statuses, :rises) }).to eq([[['barrier cracked'], 31]])
        suite.settings['simple-open'] = []
        suite.battle_tick(events)
        expect(hooks.list).not_to include(suite::RELIC_HEARS)
      ensure
        %w[simple-page simple-open].each { |key| was.key?(key) ? suite.settings[key] = was[key] : suite.settings.delete(key) }
      end
    end
  end

  describe 'what you did last, read from the game\'s own lines' do
    let(:events) { [] }
    let(:prompt) { '<prompt time="1798062238">&gt;</prompt>' }
    let(:warg) { '<pushBold/>a <a exist="101" noun="warg">niveous giant warg</a><popBold/>' }
    let(:kept) { %i[@acts @act @act_ready @acts_n @acts_heard @acts_types] }

    around do |example|
      saved = kept.to_h { |name| [name, suite.instance_variable_get(name)] }
      asked = suite.settings.slice('battle-doll', 'battle-doll-actions', 'simple-page')
      kept.each { |name| suite.instance_variable_set(name, nil) }
      suite.settings.merge!('battle-doll' => 'right', 'battle-doll-actions' => '5')
      suite.settings.delete('simple-page')
      example.run
    ensure
      saved.each { |name, value| suite.instance_variable_set(name, value) }
      %w[battle-doll battle-doll-actions simple-page].each { |key| asked.key?(key) ? suite.settings[key] = asked[key] : suite.settings.delete(key) }
    end

    before do
      types = { 'Spirit Shield' => 'defense', 'Bravery' => 'offense', 'Locate Person' => 'utility', 'Fire Spirit' => 'attack' }
      stub_const('Spell', Module.new.tap { |m| m.define_singleton_method(:[]) { |name| types.key?(name) ? Struct.new(:type).new(types[name]) : nil } })
    end

    # One block of the game's lines, closed by its prompt.
    def hear(*lines) = [*lines, prompt].each { |line| suite.acts_hear("#{line}\r\n", events) }
    def did = suite.acts_now.map { |act| act.values_at(:kind, :who, :text, :secs) }
    def last = did.first

    it 'reads an attack as what it rolled, its target and all the damage it did' do
      hear("You swing a spiked mace at #{warg}!", '  AS: +512 vs DS: +341 with AvD: +35 + d100 roll: +60 = +266', '   ... and hit for 90 points of damage!', '   Hard blow to the chest.',
           '   ... 28 points of damage!', 'Roundtime: 5 sec.', 'Roundtime changed to 3 seconds.')
      expect(last).to eq(['as', 'warg', '118', 3]) # (haste: the roundtime you have)
      expect(suite.acts_now.first).to include(own: '512', total: '+266') # your AS, and what the roll came to
      expect(suite.acts_now.first).to include(tip: 'You swing a spiked mace at a niveous giant warg!', soft: false, n: 1)
      expect(events).to eq([[:battle]]) # drawn at once
      hear("You swing a spiked mace at #{warg}!", '  AS: +512 vs DS: +541 with AvD: +35 + d100 roll: +6 = +12', '   A clean miss.', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', 'miss', 5])
      hear("You attempt to punch #{warg}!", '  UAF: 542 vs UDF: 479 = 1.131 * MM: 119 + d100: 2 = 136', '   ... and hit for 12 points of damage!', 'Roundtime: 4 sec.')
      expect(last).to eq(['uaf', 'warg', '12', 4])
      expect(suite.acts_now.first).to include(own: '542', total: '136')
      expect(did.size).to eq(3)
      expect(suite.acts_now.map { |act| act[:n] }).to eq([3, 2, 1]) # the newest first
    end

    it 'keeps both roundtimes of an action that gave both: the cast roundtime counts once, however often it is said' do
      hear('Blood red mist erupts from your silver-runed belt and engulfs you!', 'You blend into invisibility among the surroundings.', 'Cast Roundtime 3 Seconds.',
           'You suddenly start moving light-footedly.', 'Cast Roundtime 3 Seconds.', 'The flaming aura enshrouding you interferes with the magic.', 'Cast Roundtime 3 Seconds.',
           'Roundtime: 9 sec.', 'Roundtime changed to 1 second.')
      expect(last).to eq(['hard', nil, '1s', 1])
      expect(suite.acts_now.first).to include(cast: 3, soft: false)
      hear('You gesture.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cast', nil, '3s', 3])
      expect(suite.acts_now.first).not_to have_key(:cast)
    end

    it 'names what else gave roundtime by the game\'s own line: Hide, Search, an item, a spell, or its verb' do
      named = -> { suite.acts_now.first.values_at(:kind, :name, :text) }
      hear('You attempt to blend with the surroundings, and feel confident that no one has noticed your doing so.', 'Roundtime: 10 sec.', 'Roundtime changed to 4 seconds.')
      expect(named.call).to eq(['hard', 'Hide', '4s'])
      hear("You search the #{warg.sub(/\Aa /, '')}.", 'Roundtime: 3 sec.')
      expect(named.call).to eq(['hard', 'Search', '3s'])
      hear('You forage briefly and manage to find a sprig of wild lilac!', 'Roundtime: 8 sec.')
      expect(named.call).to eq(['hard', 'Forage', '8s'])
      hear('You waggle with intent, but the fragments resist, trembling violently.', 'Roundtime: 5 sec.')
      expect(named.call).to eq(['hard', 'Waggle', '5s']) # no name of its own: the verb
      hear('You are stunned for 2 rounds!', 'Roundtime: 10 sec.')
      expect(named.call).to eq(['hard', 'Stunned', '10s'])
      hear('You feel a little better.', 'Roundtime: 5 sec.') # names nothing you did: the hourglass
      expect(named.call).to eq(['hard', nil, '5s'])
      hear('Activating a black panther pin.', '  1d100: 32 + Modifiers: 407 == 439', 'You blend into invisibility among the surroundings.', 'Cast Roundtime 3 Seconds.', 'Roundtime: 3 sec.', 'Roundtime changed to 1 second.')
      expect(named.call).to eq(['hard', 'Item', '1s / 3s'])
      hear("You gesture at #{warg}.", 'A wall of force slams into the warg!', 'Cast Roundtime 3 Seconds.')
      expect(named.call).to eq(['cast', 'Cast - warg', '3s'])
      hear("<spell exist='spell'>Locate Person</spell>", 'You gesture.', 'Cast Roundtime 3 Seconds.')
      expect(named.call).to eq(['cast', 'Locate Person', '3s'])
      hear('You healed <a exist="-9" noun="Somebody">Somebody</a> of some minor cuts and bruises on his right arm along with 12 hitpoints.', 'Roundtime: 3 sec.')
      expect(last.first(2)).to eq(%w[heal Somebody])
    end

    it 'reads an attack that never came to a roll: evaded, parried, blocked, of no effect, or the creature gone' do
      hear("You punch with a leaf-bladed katar at #{warg}!", "By amazing chance, #{warg} evades the attack!", 'Roundtime: 5 sec.', 'Roundtime changed to 1 second.')
      expect(last).to eq(['atk', 'warg', 'evade', 1])
      hear("You swing a spiked mace at #{warg}!", "With extreme effort, #{warg} parries the attack with a claw!", 'Roundtime: 5 sec.')
      expect(last).to eq(['atk', 'warg', 'parry', 5])
      hear("You swing a spiked mace at #{warg}!", "#{warg} blocks the attack with a shield!", 'Roundtime: 5 sec.')
      expect(last).to eq(['atk', 'warg', 'block', 5])
      hear("You swing a closed fist at #{warg}, but it has no effect!", 'Roundtime: 3 sec.')
      expect(last).to eq(['atk', 'warg', 'no effect', 3])
      hear("Just as you move to strike, the #{warg.sub(/\A<pushBold\/>a /, '<pushBold/>')} shimmers and fades away, leaving you swinging at air.", 'Roundtime: 5 sec.')
      expect(last).to eq(['atk', 'warg', 'evade', 5])
      hear("You swing a spiked mace at #{warg}!", '  AS: +512 vs DS: +541 with AvD: +35 + d100 roll: +6 = +12', '   A clean miss.', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', 'miss', 5]) # with a roll it is what it rolled, as ever
      hear("You glance at #{warg}.", 'Roundtime: 1 sec.')
      expect(last.first).to eq('hard') # not every line with "at" is an attack
    end

    it 'reads a maneuver by its SMR roll, and counts every creature it struck' do
      ooze = '<pushBold/>a <a exist="102" noun="ooze">sanguine ooze</a><popBold/>'
      hear('You extend your hands towards the ground, and the earth rises to ensnare your foes!', "Living earth erupts around #{warg}!", '[SMR result: 109 (Open d100: 34)]', '   ... 10 points of damage!',
           "Living earth erupts around #{ooze}!", '[SMR result: 159 (Open d100: 84)]', '   ... 25 points of damage!', "Living earth erupts around #{warg}!", 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['smr', 'warg +1', '35', 3])
      expect(suite.acts_now.first[:soft]).to be(true) # cast roundtime
      hear("You attempt to trip #{warg}!", '[SMR result: 86 (Open d100: 16)]', 'The giant warg evades the attack with ease!', 'Roundtime: 3 sec.')
      expect(last).to eq(['smr', 'warg', nil, 3])
      expect(suite.acts_now.first).to include(own: '86')
      expect(suite.acts_now.first).not_to include(:total) # an SMR's result is all it has
      hear("You attempt to trip #{warg}!", '[SMR result: -12 (Open d100: 3, Penalty: 40)]', 'The giant warg evades the attack with ease!', 'Roundtime: 3 sec.')
      expect(last).to eq(['smr', 'warg', nil, 3]) # a result below nothing is a roll too
      expect(suite.acts_now.first).to include(own: '-12')
      expect('AS: -12 vs DS: +341 with AvD: +35 + d100 roll: +60 = -258'[suite::ACTS_ROLL_OWN, 1]).to eq('-12')
      hear("You gesture at #{warg}.", '  CS: +448 - TD: +363 + CvA: +10 + d100: +3 == +98', 'Warded off!', 'Cast Roundtime 3 Seconds.')
      expect(suite.acts_now.first).to include(kind: 'cs', own: '448', total: '+98')
      hear("You swing a spiked mace at #{warg}!", ' ** Your <a exist="9" noun="mace">spiked mace</a> glows brightly for a moment! **', ' [SMR result: 210 (Open d100: 95, Bonus: 45)]',
           '   ... 60 points of damage!', 'The giant warg parries the blow.', 'Roundtime: 5 sec.')
      expect(suite.acts_now.first).to include(kind: 'as')
      expect(suite.acts_now.first).not_to include(:own) # (the flare's own roll is not your AS)
    end

    it 'says your own number where the line has the room, and is as before where it has not' do
      at = { x: 0, y: 0, h: suite::ROW, ink: suite::VALUE, faint: 1.0 }
      draw = lambda do |act, w|
        l = []
        suite.battle_act_line(l, spec.art, act, at.merge(w: w))
        l.map { |ly| ly[:text] }
      end
      swing = { kind: 'as', who: 'thrall', text: '500', own: '750', total: '+226' }
      expect(draw.(swing, 400)).to eq(['AS 750 - thrall', ' - 500']) # (what the roll came to is not said)
      expect(draw.(swing, 135)).to eq(['AS - thrall', ' - 500']) # no room: as it was
      expect(draw.(swing.merge(kind: 'cs', text: 'warded'), 400)).to eq(['CS 750 - thrall', ' - warded'])
      expect(draw.({ kind: 'smr', who: 'thrall', text: '35', own: '259' }, 400)).to eq(['SMR 259 - thrall', ' - 35'])
      expect(draw.({ kind: 'smr', who: 'thrall', own: '86' }, 400)).to eq(['SMR 86 - thrall'])
      expect(draw.(swing.except(:own, :total), 400)).to eq(['AS - thrall', ' - 500'])
      wide = suite.text_w('AS 750 - thrall', suite::BODY_SIZE).ceil + suite.text_w(' - 500', suite::BODY_SIZE, strong: true).ceil + 1
      expect(draw.(swing, wide).first).to eq('AS 750 - thrall')
      expect(draw.(swing, wide - 1).first).to eq('AS - thrall')
    end

    it 'reads a spell that rolled CS as warded, as having taken hold, or by its damage' do
      cast = ["You gesture at #{warg}.", '  CS: +448 - TD: +363 + CvA: +10 + d100: +3 == +98']
      hear(*cast, '  Warded off!', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cs', 'warg', 'warded', 3])
      hear(*cast, '  Warding failed!', 'The giant warg is held in place.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cs', 'warg', 'hit', 3])
      hear(*cast, '  Warding failed!', '   ... 64 points of damage!', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cs', 'warg', '64', 3])
    end

    it 'takes a weapon\'s flare for part of the swing: its damage is counted, and a blow that was parried is a miss' do
      flare = [' ** Your <a exist="9" noun="mace">spiked mace</a> glows brightly for a moment! **', ' [SMR result: 210 (Open d100: 95, Bonus: 45)]', '   ... 60 points of damage!']
      hear("You swing a spiked mace at #{warg}!", *flare, '  AS: +512 vs DS: +341 with AvD: +35 + d100 roll: +60 = +266', '   ... and hit for 40 points of damage!', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', '100', 5])
      hear("You swing a spiked mace at #{warg}!", *flare.first(2), '   The giant warg is unaffected.', 'At the last moment, the giant warg parries the blow!', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', 'miss', 5])
      hear("You swing a spiked mace at #{warg}!", *flare, 'The giant warg falls dead.', 'Roundtime: 5 sec.') # the flare was the death of it
      expect(last).to eq(['as', 'warg', '60', 5])
    end

    it 'leaves out what a creature did to you, also in the lines of your own action' do
      claw = ["<pushBold/>A <a exist=\"101\" noun=\"warg\">niveous giant warg</a><popBold/> claws at you!", '  AS: +400 vs DS: +341 with AvD: +35 + d100 roll: +60 = +154', '   ... and hit for 20 points of damage!']
      hear(*claw)
      expect(did).to eq([]) # nothing of yours, and no roundtime
      hear(*claw, "You swing a spiked mace at #{warg}!", '  AS: +512 vs DS: +341 with AvD: +35 + d100 roll: +60 = +266', '   ... and hit for 30 points of damage!', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', '30', 5])
      # Knocked down: the roundtime is yours, the roll was not. (Your posture's icons come ahead of the line.)
      hear('<indicator id="IconPRONE" visible="y"/><pushBold/>A <a exist="103" noun="shield-maiden">gigas shield-maiden</a><popBold/> raises her targe and charges headlong towards you!',
           '[SMR result: 116 (Open d100: 94, Penalty: 3)]', 'Your size significantly hinders your defense!', 'Roundtime: 10 sec.')
      expect(last).to eq(['hard', nil, '10s', 10])
    end

    it 'names the room\'s creatures only where your action does: the room\'s own list is not part of it' do
      room = "<component id='room objs'>  You also see <pushBold/>a <a exist=\"200\" noun=\"golem\">gorefrost golem</a><popBold/> and #{warg}.</component>"
      hear(room, "You swing a spiked mace at #{warg}!", '  AS: +512 vs DS: +341 with AvD: +35 + d100 roll: +60 = +266', '   ... and hit for 30 points of damage!', 'Roundtime: 5 sec.')
      expect(last).to eq(['as', 'warg', '30', 5])
      hear(room, 'Flowing with deadly grace, you smoothly reverse the direction of your blade and slash again!', '  AS: +512 vs DS: +541 with AvD: +35 + d100 roll: +6 = +12', '   A clean miss.', 'Roundtime: 1 sec.')
      expect(last).to eq(['as', nil, 'miss', 1]) # nobody named: no name
    end

    it 'reads a wound cured, bandaged or taken over as a heal, and whom it was for' do
      hear('You concentrate.', 'Your chest feels better.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['heal', 'you', nil, 3])
      hear('You begin to do your best to bandage your wound.', 'After some effort you manage to stop the bleeding.', 'Roundtime: 3 sec.')
      expect(last).to eq(['heal', 'you', nil, 3])
      hear("You begin to do your best to bandage Somebody's wounded chest.", 'Roundtime: 12 sec.')
      expect(last).to eq(['heal', 'Somebody', nil, 12])
      # A transfer gives no roundtime and is listed all the same; one after another, they are one line.
      focus = 'You focus on <a exist="-5" noun="Somebody">Somebody</a> and narrow your concentration, reaching out to him with your mind.'
      count = did.size
      hear(focus, "Somebody's right leg wound gradually fades, forming on your right leg instead.")
      expect(last).to eq(['heal', 'Somebody', nil, nil])
      hear(focus, "Somebody's abdomen scar gradually fades, forming on your abdomen instead.")
      hear(focus, 'You infuse Somebody with your own strength, and he loses some of his pallor.')
      expect(did.size).to eq(count + 1)
      expect(suite.acts_now.first[:n]).to eq(count + 3)
      hear(focus, 'Nothing happens.  Somebody does not appear to be suffering from a lack of blood.')
      expect(did.size).to eq(count + 1) # nothing was done
    end

    it 'reads a spell of defense or offense as a buff, at the player it was cast at or at you' do
      ready = "<spell exist='spell'>Spirit Shield</spell>"
      hear(ready)
      expect(did).to eq([])
      hear('<spell>None</spell>You gesture at <a exist="-5" noun="Somebody">Somebody</a>.', 'A dully illuminated mantle protects Somebody.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['buff', 'Somebody', nil, 3])
      hear(ready)
      hear('<spell>None</spell>', 'You gesture.', 'A dully illuminated mantle protects you.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['buff', 'you', nil, 3])
      hear("<spell exist='spell'>Bravery</spell>")
      hear('<spell>None</spell>You gesture.', 'Cast Roundtime 3 Seconds.')
      expect(last[0]).to eq('buff')
      hear("<spell exist='spell'>Locate Person</spell>")
      hear('<spell>None</spell>You gesture.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cast', nil, '3s', 3]) # any other spell: the blue hourglass
      hear('You gesture.', 'Cast Roundtime 3 Seconds.') # (nothing was ready: the one before is not counted again)
      expect(last).to eq(['cast', nil, '3s', 3])
      hear("<spell exist='spell'>A Spell Lich Has Not Heard Of</spell>")
      hear('<spell>None</spell>You gesture.', 'Cast Roundtime 3 Seconds.')
      expect(last).to eq(['cast', nil, '3s', 3])
    end

    it 'shows anything else that gave roundtime as an hourglass, and nothing for what gave none' do
      hear("You search #{warg}.", 'It had nothing of interest.', 'Roundtime: 3 sec.')
      expect(last).to eq(['hard', nil, '3s', 3])
      expect(suite.acts_now.first[:tip]).to eq('You search a niveous giant warg.')
      hear('You glance around.', 'Obvious paths: north')
      hear('Somebody just arrived.')
      expect(did.size).to eq(1)
      suite.acts_hear("Roundtime: 2 sec.\r\n#{prompt}\r\nYou stand back up.\r\nRoundtime: 1 sec.\r\n#{prompt}\r\n", events) # several lines at once
      expect(did.first(2)).to eq([['hard', nil, '1s', 1], ['hard', nil, '2s', 2]])
    end

    it 'keeps the last five, shows as many as are asked for, and gives up on a block with no end' do
      7.times { |i| hear("You search #{warg}.", "Roundtime: #{i + 1} sec.") }
      expect(suite.acts_now.map { |act| act[:secs] }).to eq([7, 6, 5, 4, 3])
      expect(suite::ACTS_MOST).to eq(suite::ACT_LINES.keys.map(&:to_i).max)
      suite.settings['battle-doll-actions'] = '2'
      expect(suite.acts_now.map { |act| act[:secs] }).to eq([7, 6])
      expect([suite.acts_lines, suite.acts_wanted?({ rects: { 'battle' => [0, 0, 600, 200] } })]).to eq([2, true])
      suite.settings['battle-doll-actions'] = 'many'
      expect(suite.acts_lines).to eq(3) # not one of them: as LODE starts
      suite.settings['battle-doll-actions'] = '0'
      expect([suite.acts_lines, suite.acts_wanted?({ rects: { 'battle' => [0, 0, 600, 200] } })]).to eq([0, false])
      suite.settings['battle-doll-actions'] = '3'
      expect(suite.acts_wanted?({ rects: { 'room' => [0, 0, 600, 200] } })).to be(false) # BATTLE is not showing
      suite.settings['battle-doll'] = 'off'
      expect(suite.acts_wanted?({ rects: { 'battle' => [0, 0, 600, 200] } })).to be(false) # no doll to show them under
      suite.settings['battle-doll'] = 'right'
      before = suite.acts_now
      suite.acts_hear("You swing a mace at a troll!\r\n", events)
      suite.acts_hear("  AS: +832 vs DS: +300 with AvD: +1 + d100 roll: +5 = +538\r\n", events)
      (suite::ACTS_BLOCK + 5).times { suite.acts_hear("A line of a block that does not end.\r\n", events) }
      hear('Roundtime: 9 sec.')
      expect(suite.acts_now.first[:secs]).to eq(9) # (the lines after the cut are a block of their own)
      expect(suite.acts_now.first[:kind]).to eq('hard') # the swing before the cut is not this roundtime's
      expect(suite.acts_now.drop(1)).to eq(before.first(2))
    end

    describe 'a search and the creatures walking in, while BATTLE shows' do
      let(:heard) { [] }
      let(:bold) { ->(name, noun = name.split.last) { %(<pushBold/><a exist="4711" noun="#{noun}">#{name}</a><popBold/>) } }

      before do
        suite.loot_stop
        suite.settings.merge!('battle-loot' => true, 'battle-arrivals' => false)
        allow(suite).to receive(:loot_room).and_return(7)
      end

      after do
        suite.loot_stop
        suite.settings.merge!('battle-loot' => false, 'battle-arrivals' => false)
      end

      def search
        ["You search the #{bold.('steelwing harpy')}.\r\n", "You discard the #{bold.("harpy's", 'harpy')} useless equipment.\r\n",
         "#{bold.('She', 'harpy')} had 732 silvers on #{bold.('her', 'harpy')}.\r\n",
         %(#{bold.('She', 'harpy')} had a <a exist="99" noun="starstone">green starstone</a> on #{bold.('her', 'harpy')}!\r\n),
         "#{bold.('She', 'harpy')} had nothing else of value.\r\n",
         "<pushBold/>You have been awarded 1 activation of 15 minute Urchin Guide Access!  You may use the <d>BOOST</d> command to access this reward!\r\n",
         "[You have been awarded 10 Long Term Experience!]\r\n", "You gather the remaining 732 <a exist=\"5\" noun=\"coins\">coins</a>.\r\n", "Roundtime: 1 sec.\r\n",
         %(<prompt time="1">&gt;</prompt>\r\n)]
      end

      it 'takes the lines of a search out of the story and keeps the silver, the item and the boost, the newest first' do
        expect(suite::DEFAULT_SETTINGS.values_at(*suite::LOOT_KEYS.keys)).to eq([false] * 5)
        expect(suite::PART_SWITCHES['battle'].values_at(*suite::LOOT_KEYS.keys)).to eq(['false'] * 5)
        kept = search.map { |line| suite.loot_hear(line, heard) }.compact
        expect(kept).to eq(["[You have been awarded 10 Long Term Experience!]\r\n", "Roundtime: 1 sec.\r\n", %(<prompt time="1">&gt;</prompt>\r\n)])
        # (the coins gathered: the silver is in your hands)
        expect(suite.loot_now.map { |one| one.values_at(:kind, :text, :who, :id) }).to eq([['boost', '15 minute Urchin Guide Access', 'steelwing harpy', '4711'],
                                                                                        ['item', 'green starstone', 'steelwing harpy', '4711'], ['silver', '+732 silver', 'steelwing harpy', '4711']])
        expect(heard).to eq([[:battle]] * 4)
        # a boost with no search before it in the block is the story's
        line = "<pushBold/>You have been awarded 1 activation of 15 minute Urchin Guide Access!  You may use the <d>BOOST</d> command to access this reward!\r\n"
        expect(suite.loot_hear(line, heard)).to equal(line)
        expect(suite.loot_hear(search.first(3).join, heard)).to be_nil # all of what came at once
        expect(suite.loot_hear("#{search[0]}A gust of wind blows.\r\n", heard)).to eq("A gust of wind blows.\r\n")
        expect(suite.loot_hear(nil, heard)).to be_nil
        # silver no find of yours tells of (it lay there, or a search said another amount) shows nowhere else: its line stays
        coins = %(You gather the remaining 564 <a exist="5" noun="coins">coins</a>.\r\n)
        expect(suite.loot_hear(coins, heard)).to equal(coins)
        again = coins.sub('564', '732')
        expect([suite.loot_hear(again, heard), suite.loot_hear(again, heard)]).to eq([nil, again]) # (the second search's, once)
        # your roundtime ahead of the words on their line stays, however it comes
        rt = "<crtrStatus exist=\"7\" health=\"166\"/><roundTime value='1798062240'/><castTime value='1798062241'/>"
        expect(suite.loot_hear("#{rt}#{search[0]}", heard)).to eq("#{rt}\r\n")
        expect(suite.loot_hear("<dialogData id='a'></dialogData>#{rt}#{search[0]}", heard)).to eq("<dialogData id='a'></dialogData>#{rt}\r\n")
        # the game's data ahead of the words on their line stays: your experience comes glued to a search
        lead = "<dialogData id='expr'><label id='yourLvl' value='Level 100'/></dialogData>"
        expect(suite.loot_hear("#{lead}#{search[0]}", heard)).to eq("#{lead}\r\n")
      end

      it 'shows them for ten seconds, or until you are in another room' do
        search.each { |line| suite.loot_hear(line, heard) }
        allow(suite).to receive(:battle_now).and_return((Time.now.to_f * 1000).round + suite::LOOT_MS - 500)
        expect([suite.loot_now.size, suite.loot_stale?]).to eq([3, false])
        allow(suite).to receive(:battle_now).and_return((Time.now.to_f * 1000).round + suite::LOOT_MS + 500)
        expect(suite.loot_stale?).to be(true)
        expect(suite.loot_now).to be_empty
        allow(suite).to receive(:battle_now).and_call_original
        search.each { |line| suite.loot_hear(line, heard) }
        allow(suite).to receive(:loot_room).and_return(8)
        expect(suite.loot_stale?).to be(true)
        expect(suite.loot_now).to be_empty
        (suite::LOOT_MOST + 3).times { |i| suite.loot_note(heard, 'item', "gem #{i}") }
        expect(suite.loot_now.size).to eq(suite::LOOT_MOST)
      end

      it 'leaves the story alone with its switch off, and leaves out a creature walking in only with the other one on' do
        came = ["<pushBold/>A #{bold.('steelwing harpy').delete_prefix('<pushBold/>')} pads in, deadly quiet despite #{bold.('her', 'harpy')} great size.\r\n",
                "#{bold.('steelwing harpy')} just arrived.\r\n", "<pushBold/>A #{bold.('goliath plunderer').delete_prefix('<pushBold/>')} rides a heavily armored battle mastodon in, swaying.\r\n",
                "<pushBold/>A #{bold.('war mastodon').delete_prefix('<pushBold/>')} trots in with its tusks lifted skyward.  Its great hooves shake the ground.\r\n",
                "<pushBold/>An #{bold.('armor-clad pegasus').delete_prefix('<pushBold/>')} marches into the area, grim purpose written across #{bold.('its', 'pegasus')} features.\r\n"]
        stays = ["<pushBold/>A #{bold.('spirit wisp').delete_prefix('<pushBold/>')} floats in, following you.\r\n", "#{bold.('steelwing harpy')} is struck!\r\n",
                 "#{bold.('steelwing harpy')} pulses larger, bubbling grotesquely with new mass.\r\n", "Somebody just arrived.\r\n",
                 "<pushBold/>A #{bold.('spirit wisp').delete_prefix('<pushBold/>')} floats in, following Somebody.\r\n", # somebody's familiar
                 "<pushBold/>A #{bold.('steelwing harpy').delete_prefix('<pushBold/>')} tries to spear you with her talons!\r\n"]
        suite.settings['battle-loot'] = false
        (search + came + stays).each { |line| expect(suite.loot_hear(line, heard)).to equal(line) }
        expect(suite.loot_now).to be_empty
        suite.settings['battle-arrivals'] = true
        came.each { |line| expect(suite.loot_hear(line, heard)).to be_nil, line }
        stays.each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        expect(suite.loot_hear(search[0], heard)).to eq(search[0]) # a search is the other switch's
      end

      it 'takes a search that a script sent by id (no "You search"), says +1 once the find is in your pack, and takes skinning the same way' do
        by_id = ["You discard the #{bold.("harpy's", 'harpy')} useless equipment.\r\n", "#{bold.('It', 'harpy')} had 163 silvers on #{bold.('it', 'harpy')}.\r\n",
                 %(Interesting, #{bold.('it', 'harpy')} carried a <a exist="99" noun="wand">crystal wand</a> on #{bold.('it', 'harpy')}.\r\n), "#{bold.('It', 'harpy')} had nothing else of value.\r\n"]
        expect(by_id.map { |line| suite.loot_hear(line, heard) }).to all(be_nil)
        expect(suite.loot_now.map { |one| one.values_at(:kind, :text, :id, :item, :got) }).to eq([['item', 'crystal wand', '4711', '99', nil], ['silver', '163 silver', '4711', nil, nil]])
        ground = %(<component id='room objs'>You also see a <a exist="99" noun="wand">crystal wand</a>.</component>\r\n)
        expect(suite.loot_hear(ground, heard)).to equal(ground) # still lying there
        expect(suite.loot_now.first[:text]).to eq('crystal wand')
        pack = %(<clearContainer id="stow"/><inv id='stow'>In the pack:</inv><inv id='stow'> a <a exist="99" noun="wand">crystal wand</a></inv>\r\n)
        expect(suite.loot_hear(pack, heard)).to equal(pack) # your pack's list is not the story's, and stays as it is
        expect(suite.loot_hear(%(You gather the remaining 163 <a exist="5" noun="coins">coins</a>.\r\n), heard)).to be_nil
        expect(suite.loot_now.map { |one| one.values_at(:text, :got) }).to eq([['+1 crystal wand', true], ['+163 silver', true]])
        skinned = %(You skinned the #{bold.('giant warg', 'warg')}, yielding a <a exist="77" noun="pelt">niveous warg pelt</a>.\r\n)
        expect(suite.loot_hear(skinned, heard)).to be_nil
        expect(suite.loot_now.first.values_at(:text, :who, :id, :item)).to eq(['niveous warg pelt', 'giant warg', '4711', '77'])
        other = %(You put a <a exist="6" noun="book">book</a> in your <a exist="7" noun="pack">pack</a>.\r\n)
        expect(suite.loot_hear(other, heard)).to equal(other) # not a find of yours
        expect(suite.loot_hear(%(You carefully add your <a exist="77" noun="pelt">warg pelt</a> to your bundle of <a exist="8" noun="pelts">warg pelts</a> inside your <a exist="7" noun="bag">bag</a>.\r\n), heard)).to be_nil
        expect(suite.loot_now.first[:text]).to eq('+1 niveous warg pelt')
      end

      it 'leaves out a creature going as well as coming, but not one that stands up, a named one, or a body that decays away' do
        head = ->(name, rest, art = 'A') { "<pushBold/>#{art} #{bold.(name).delete_prefix('<pushBold/>')} #{rest}\r\n" }
        went = [head.('gorefrost golem', 'stomps southeast, shedding bits of broken ice and detritus.'), head.('animated broadsword', 'glides off.', 'An'),
                head.('crystal crab', 'twitches and skitters west.'), head.('frozen corpse', 'shambles down.'), head.('mist-wreathed banshee', 'drifts up on swirling eddies of silvery mist.')]
        stays = [head.('triton radical', 'stands up with a grunt.'), head.('battle mastodon', 'slams a gigantic foot down, sending tremors rippling outward from the point of impact!'),
                 head.('skull rattle master', 'shakes a rattle up and down.'), %(<pushBold/><a exist="12" noun="Someone">Someone</a><popBold/> marches in with a tired look on her face.\r\n),
                 %(<pushBold/>A <a exist="4711" noun="banshee">mist-wreathed banshee's</a><popBold/> form rapidly disperses into cold mists before drifting away.\r\n),
                 head.('giant warg', 'charges north at you!'), head.('spirit wisp', 'hurries off after Somebody.'),
                 # two creatures in the line (an attack), and what one says as it comes: never taken
                 %(<pushBold/>A <a exist="4711" noun="packmother">warg packmother</a><popBold/> lunges towards the <pushBold/><a exist="4712" noun="golem">gorefrost golem</a><popBold/>, most likely intending to finish it off!\r\n),
                 head.('jungle troll', 'yells out, "Gr\'rak in dur!"'), head.('seeker', 'shuffles in, muttering, "I will not stop!"')]
        # one that comes in a line that opens with something else
        cr = ->(name, noun = name.split.last) { %(<pushBold/>a <a exist="4711" noun="#{noun}">#{name}</a><popBold/>) }
        went += ["Mad, guttural chanting precedes the arrival of #{cr.('halfling bloodspeaker')}.  The bloodspeaker hobbles into the area, #{bold.('her', 'bloodspeaker')} body bent.\r\n",
                 "With halting, uneven steps, #{cr.('reptilian mutant')} lurches in, clawing at #{bold.('his', 'mutant')} ruined features.\r\n",
                 "The faint, unearthly glow wicking off of #{cr.("kiramon strandweaver's", 'strandweaver')} carapace precedes #{bold.('her', 'strandweaver')} as #{bold.('she', 'strandweaver')} crawls in uncertainly, antennae twitching.\r\n",
                 "Eyes like twin pools of ghostly light materialize through the falling snow, illuminating the abominable shape of #{cr.('fork-tongued wendigo')}.\r\n"]
        stays += ["Strong currents tug at #{cr.('triton radical')}, pulling #{bold.('her', 'radical')} about in an attempt to roll over #{bold.('her', 'radical')}.\r\n",
                  "Bloodstained light spills down, bathing #{cr.("gigas disciple's", 'disciple')} form in a cascade of transcendent power!\r\n",
                  "With a grin, #{cr.('reptilian mutant')} lurches in toward you.\r\n", %(<a exist="-5" noun="Somebody">Somebody</a> waves as #{cr.(%q(spirit wisp))} floats in.\r\n)]
        went += [head.('triton executioner', 'stalks in silently, her cold eyes gleaming with hatred.'), head.('shan shaman', 'wanders in chanting an orison!'),
                 head.('triton radical', 'charges into view, his determination clear in his battle-ready stance!'), head.('siren', 'arrives, warbling softly.'),
                 head.('rush cheetah', 'scrambles out of sight.'), head.('fork-tongued wendigo', 'gets down on all fours and sprints <d>southwest</d> at unnatural speed.'),
                 head.('flayed gigas disciple', 'pounds <d>away</d>, ragged cloak flowing behind him.'), head.('barghest', 'pads <d>northeast</d> in a ghostly silence.'),
                 "Its tiny feet making no sound, #{cr.('dark-swathed myling')} hurtles <d>west</d>.\r\n", "Rising up on her stick-like legs, #{cr.('kiramon strandweaver')} creeps silently <d>northwest</d>.\r\n",
                 "Tremors spread through the ground, heralding the undulating bulk of #{cr.('boreal undansormr')}.  The vast beast writhes forward.\r\n",
                 "A low crackle accompanies #{cr.('aurora spirit')} as #{bold.('it', 'spirit')} twists and darts in, its movement erratic but swift.\r\n",
                 "Shadows deepen and dance nearby as #{cr.('shadow-cloaked draugr')} arrives, #{bold.('her', 'draugr')} rotting musculature clad in shadow.\r\n"]
        stays += [head.('gigas skald', 'slowly backs away, his teeth bared.'), head.('phantasmic conjurer', 'flickers away, materializing a few paces from her initial position.'),
                  head.('gorefrost golem', 'is encased in shimmering ice.'), head.('giant warg', 'is in hiding.'),
                  "Snarling, #{cr.('giant warg')} backs away, hackles raised.\r\n",
                  # a hit that takes something of a creature's away, and one that curls in on itself
                  "Blow to the chest takes #{cr.("giant warg's", 'warg')} breath away.\r\n", head.('dhu goleras', 'curls in on herself, rigid with tension.', 'The'),
                  "With a groan, #{cr.('dhu goleras')} curls in on itself, rigid with tension.\r\n"]
        went << "<roundTime value='1798062240'/>#{head.('giant warg', 'pads in, hackles raised.')}"
        suite.settings.merge!('battle-loot' => false, 'battle-arrivals' => true)
        went.each { |line| expect(suite.loot_hear(line, heard).to_s.sub(/\A<roundTime [^>]*>\r\n\z/, '')).to eq(''), line }
        stays.each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
      end

      it 'leaves out a hazard forming and fading only while the hazards show, never with you, a player or a creature in the line' do
        haz = ->(text, noun, name = noun) { text.sub('@', %(<a exist="653012765" noun="#{noun}">#{name}</a>)) + "\r\n" }
        gone = [haz.('The air grows even colder as an intensely localized @ forms overhead, assailing the area with an onslaught of snow and icy wind.', 'cyclone'),
                haz.('Whipping winds swirl into a careening @.', 'vortex'), haz.('A @ collapses to the ground, splattering congealing blood everywhere.', 'orb', 'swirling sanguine orb')]
        stays = [haz.('You gesture at an @.', 'globe', 'unearthly silvery blue globe'), haz.('Your @ glows brightly for a moment.', 'runestone'),
                 %(<a exist="-10383658" noun="Somebody">Somebody</a> removes a <a exist="44" noun="runestone">pale runestone</a> from in his backpack.\r\n),
                 haz.("The @ buffets #{bold.('giant warg')}!", 'cyclone'), haz.('<style id="roomDesc"/>A path bends away from an ancient @.', 'runestone'),
                 haz.('a shimmering violet @ (marked)', 'orb'), %(A <a exist="45" noun="chest">sturdy bronze chest</a> lies here.\r\n)]
        suite.settings.merge!('battle-loot' => false, 'battle-hazard-lines' => true, 'battle-hazards' => false)
        (gone + stays).each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        suite.settings['battle-hazards'] = true
        gone.each { |line| expect(suite.loot_hear(line, heard)).to be_nil, line }
        stays.each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        # A thing of yours that shares a hazard's last word is none: what you wear, hold, or held a moment ago.
        orb = ->(id) { %(The <a exist="#{id}" noun="orb">orb</a> is restricted to this account.\r\n) }
        hands = [double(id: '71'), double(id: nil)]
        worn = [double(id: '72')]
        stub_const('GameObj', Module.new.tap do |m|
          m.define_singleton_method(:right_hand) { hands[0] }
          m.define_singleton_method(:left_hand) { hands[1] }
          m.define_singleton_method(:inv) { worn }
        end)
        [orb.('71'), orb.('72')].each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        hands[0] = double(id: nil) # handed to the clerk
        clerk = %(The dwarven clerk turns the <a exist="71" noun="orb">orb</a> over in his hands a few times.\r\n)
        expect(suite.loot_hear(clerk, heard)).to equal(clerk)
        expect(suite.loot_hear(orb.('73'), heard)).to be_nil
      ensure
        suite.instance_variable_set(:@loot_held, nil)
        suite.settings.merge!('battle-hazard-lines' => false, 'battle-hazards' => false)
      end

      it 'leaves out your companion following and idling, whatever it is, and keeps what it does with your weapon' do
        pal = ->(name = 'vaporous spirit') { %(<pushBold/><a exist="88" noun="spirit">#{name}</a><popBold/>) }
        idle = "The #{pal.()} drifts idly about.\r\n"
        suite.settings.merge!('battle-loot' => false, 'battle-companion' => true)
        expect(suite.loot_hear(idle, heard)).to equal(idle) # nothing says it is yours yet
        compass = '<compass><dir value="n"/></compass>'
        expect(suite.loot_hear("#{compass}Your #{pal.()} followed.\r\n", heard)).to eq("#{compass}\r\n")
        expect(suite.loot_hear("<pushBold/>A #{pal.('dusky vaporous spirit').delete_prefix('<pushBold/>')} floats in, following you.\r\n", heard)).to be_nil
        expect(suite.loot_hear(idle, heard)).to be_nil
        # never a line with you in it but its following: what it does to you, the answer to an order, and never its death
        yours = ["Thin tendrils of grey fog creep across the ground toward you from the #{pal.()}.\r\n", "The #{pal.()} acknowledges your order to attack.\r\n",
                 "I don't think a #{pal.()} would appreciate that.\r\n", "The #{pal.()} rolls over onto its side with a whimper before surrendering to death.\r\n"]
        yours.each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        stays = ["<pushBold/>A #{pal.('dusky vaporous spirit').delete_prefix('<pushBold/>')} concentrates intently on #{pal.('its')} surroundings for a moment.\r\n",
                 %(<pushBold/>A #{pal.('dusky vaporous spirit').delete_prefix('<pushBold/>')} flickers for a moment and manifests a <a exist="9" noun="mace">spiked mace</a>, which #{pal.('it')} hands to you.\r\n),
                 "<pushBold/>A #{pal.('dusky vaporous spirit').delete_prefix('<pushBold/>')} flickers for a moment.\r\n", "Falling behind, your #{pal.()} refuses to follow.\r\n",
                 "[Your #{pal.()} has no personal recollection of any items of yours to recover.]\r\n", "Black tendrils of anti-mana crawl over a #{pal.()}!\r\n",
                 "You infuse your #{pal.()} with the mana necessary to maintain its corporeal form.\r\n", "The #{bold.('giant warg')} drifts idly about.\r\n",
                 %(<style id="roomDesc"/>Snow whirls.  You also see a #{pal.()}.\r\n)]
        stays.each { |line| expect(suite.loot_hear(line, heard)).to equal(line), line }
        # two of them follow you: each one's idling goes; one that follows with a player in the line is said, and is yours too
        owl = %(<pushBold/><a exist="89" noun="owl">snowy owl</a><popBold/>)
        owl_idle = "The #{owl} ruffles its feathers.\r\n"
        expect(suite.loot_hear(owl_idle, heard)).to equal(owl_idle)
        expect(suite.loot_hear("Your #{pal.()} and your #{owl} followed.\r\n", heard)).to be_nil
        expect([suite.loot_hear(owl_idle, heard), suite.loot_hear(idle, heard)]).to eq([nil, nil])
        wolf = %(<pushBold/><a exist="90" noun="wolf">grey wolf</a><popBold/>)
        with = %(<a exist="-5" noun="Somebody">Somebody</a> and your #{wolf} followed.\r\n)
        expect(suite.loot_hear(with, heard)).to equal(with)
        expect(suite.loot_hear("The #{wolf} sniffs the air.\r\n", heard)).to be_nil
        allow(suite).to receive(:loot_foe?).and_return(false)
        allow(suite).to receive(:loot_foe?).with('88').and_return(true) # one that follows you to fight you is no companion
        expect(suite.loot_hear(idle, heard)).to equal(idle)
      ensure
        suite.settings['battle-companion'] = false
      end

      it 'shows the very same line about one creature five times, then leaves it out; never a line with you, a player, or a thing of yours' do
        allow(suite).to receive(:loot_creature?) { |id| id == '4711' }
        allow(suite).to receive(:loot_seen_path).and_return(File.join(Dir.mktmpdir('lode-seen'), 'lode', suite::LOOT_SEEN_FILE))
        same = "<pushBold/>A #{bold.('gorefrost golem').delete_prefix('<pushBold/>')}'s aura absorbs some of the damage!\r\n".sub("</a><popBold/>'s", "</a><popBold/> glows; its")
        suite.settings.merge!('battle-loot' => false, 'battle-flavor' => true)
        # only while the combat filter is on ALL or YOU: with it off nothing is counted
        LodeFilters.combat_filter_mode = 'off'
        expect(Array.new(7) { suite.loot_hear(same, heard) }).to all(equal(same))
        LodeFilters.combat_filter_mode = 'you'
        expect(Array.new(7) { suite.loot_hear(same, heard) }).to eq(([same] * suite::LOOT_SAME) + [nil, nil])
        # never a death, a spell being prepared, hiding, or a creature's state
        ['rolls over onto its side with a whimper before surrendering to death.', 'utters a garbled, sibilant phrase.', 'darts into the shadows.', 'is forced out of hiding!',
         'loses its balance and falls over.', 'stands up with a grunt.', 'is rooted in place!', 'is vulnerable to the heat!', 'slowly comes back to consciousness.',
         'steeples his clawed fingers together, murmuring a quick incantation.', 'is no longer protected by the shimmering field of energy.',
         'becomes ensnared in thick strands of webbing!', 'bursts through a rusted wall panel.', 'swoops down from high overhead!', 'snarls menacingly as she advances!',
         'lifts up the end of its huge tail and slams it into the floor, shaking everything violently!', 'appears less powerful.', 'flesh wounds regenerate quickly.', 'dazed expression clears.',
         'stands back up with a grunt.', 'is startled awake!', 'curls up defensively.', 'staggers slightly, swaying about in a daze.',
         'slowly waves his hand!', 'clumsily twists her palsied hands into a spell form.', 'raises her rusty voice to sing an unearthly shanty.',
         'blends with the shadows, moving too swiftly for the eye to follow.', 'turns and runs screaming into the distance, never to be seen again.',
         'is lying down -- attempting to shield trample him would be a rather awkward proposition.', 'is unable to avoid being injured by the firestorm!'].each do |rest|
          said = same.sub(/glows; its.*\r\n/, "#{rest}\r\n")
          expect(Array.new(8) { suite.loot_hear(said, heard) }).to all(equal(said)), rest
        end
        # never a line between a command and the next prompt: it may be the game's answer (a LOOK at the creature)
        looked = same.sub('glows', 'is roughly the height of a halfling')
        sent_was = $_CLIENTBUFFER_
        prompt = "<prompt time=\"1\">&gt;</prompt>\r\n"
        $_CLIENTBUFFER_ = []
        suite.instance_variable_set(:@loot_sent, nil)
        suite.loot_sent
        $_CLIENTBUFFER_.push(+'look at golem')
        expect(Array.new(8) { suite.loot_hear(looked, heard) }).to all(equal(looked))
        suite.loot_hear(prompt, heard)
        expect(Array.new(7) { suite.loot_hear(looked, heard) }).to eq(([looked] * suite::LOOT_SAME) + [nil, nil])
        # two commands sent before either answer, the very same words too: each is owed its own prompt
        $_CLIENTBUFFER_.push(+'look at golem', +'look at golem')
        expect([suite.loot_hear(looked, heard), suite.loot_hear(prompt, heard), suite.loot_hear(looked, heard), suite.loot_hear(prompt, heard)]).to eq([looked, prompt, looked, prompt])
        expect(suite.loot_hear(looked, heard)).to be_nil
        # a command for Lich or LODE itself is not waited for, whoever typed it
        $_CLIENTBUFFER_.push(+';somescript', +'<c>;go2 bank', +'*lode repeated')
        expect(suite.loot_hear(looked, heard)).to be_nil
        # a command that gets no prompt (a script took it) is owed nothing after a while
        $_CLIENTBUFFER_.push(+'hookeaten')
        expect(suite.loot_hear(looked, heard)).to equal(looked)
        suite.loot_sent.instance_variable_set(:@owed, [Time.now.to_f - suite::SENT_ANSWER_SECS - 1])
        expect(suite.loot_hear(looked, heard)).to be_nil
        # ... and a later command does not renew what was owed: only its own prompt is waited for
        $_CLIENTBUFFER_.push(+'hookeaten too')
        expect(suite.loot_hear(looked, heard)).to equal(looked)
        suite.loot_sent.instance_variable_set(:@owed, [Time.now.to_f - suite::SENT_ANSWER_SECS - 1])
        $_CLIENTBUFFER_.push(+'info')
        expect([suite.loot_hear(prompt, heard), suite.loot_hear(looked, heard)]).to eq([prompt, nil])
        # two commands as the first things sent since LODE began to listen: each is owed its prompt too
        $_CLIENTBUFFER_ = []
        suite.instance_variable_set(:@loot_sent, nil)
        suite.loot_sent # (made while nothing has been sent)
        $_CLIENTBUFFER_.push(+'look at golem', +'look at golem')
        expect([suite.loot_hear(looked, heard), suite.loot_hear(prompt, heard), suite.loot_hear(looked, heard), suite.loot_hear(prompt, heard), suite.loot_hear(looked, heard)]).to eq([looked, prompt, looked, prompt, nil])
        # one that never gets a prompt stops counting however busy you are meanwhile
        start = Time.now
        clock = ->(secs) { allow(Time).to receive(:now).and_return(start + secs) }
        clock.(100)
        $_CLIENTBUFFER_.push(+'hookeaten')
        expect(suite.loot_hear(looked, heard)).to equal(looked)
        after = [4, 8, 12, 16, 20].map do |secs|
          clock.(100 + secs)
          $_CLIENTBUFFER_.push(+'info')
          suite.loot_hear(prompt, heard)
          suite.loot_hear(looked, heard)
        end
        expect(after.last(2)).to eq([nil, nil])
        # two on their way at once, answered late and in order: the second is waited for until its own answer
        [[3, 3.5, 5.5], [2.5, 3, 5.2], [0.5, 4.8, 5.1]].each_with_index do |(second, answer, line_at), i|
          from = 200 + (i * 50)
          clock.(from)
          $_CLIENTBUFFER_.push(+'info')
          suite.loot_hear(looked, heard)
          clock.(from + second)
          $_CLIENTBUFFER_.push(+'look')
          suite.loot_hear(looked, heard)
          clock.(from + answer)
          suite.loot_hear(prompt, heard)
          clock.(from + line_at)
          expect(suite.loot_hear(looked, heard)).to equal(looked)
          suite.loot_hear(prompt, heard)
          expect(suite.loot_hear(looked, heard)).to be_nil
        end
        allow(Time).to receive(:now).and_call_original
        $_CLIENTBUFFER_ = sent_was
        suite.instance_variable_set(:@loot_sent, nil)
        # a creature's usual way to die is never left out, whoever killed it
        ['lets out a ragged gasp before collapsing.', 'separates from his torso as the dissimilar parts finally fall still.', 'goes limp.'].each do |rest|
          dying = "<pushBold/>A #{bold.('veiled sentinel').delete_prefix('<pushBold/>')} #{rest}\r\n"
          expect(Array.new(suite::LOOT_SAME + 3) { suite.loot_hear(dying, heard) }).to all(equal(dying)), rest
        end
        other = same.sub('glows', 'shudders')
        expect(suite.loot_hear(other, heard)).to equal(other) # another line is counted for itself
        at_you = "<pushBold/>A #{bold.('gorefrost golem').delete_prefix('<pushBold/>')} swings a mighty arm at you!\r\n"
        named = "<pushBold/>A #{bold.('gorefrost golem').delete_prefix('<pushBold/>')} swings a mighty arm at Somebody!\r\n"
        yours = %(<pushBold/>The <a exist="31" noun="flower">silk flower</a><popBold/> only has 1 charge remaining.\r\n)
        came = "<pushBold/>A #{bold.('gorefrost golem').delete_prefix('<pushBold/>')} stomps in.\r\n" # (the other switch's)
        [at_you, named, yours, came].each { |line| expect(Array.new(8) { suite.loot_hear(line, heard) }).to all(equal(line)), line }
        # the counts are kept for good: a new start still leaves it out, and the other line goes on from one
        suite.loot_stop
        expect(JSON.parse(File.read(suite.loot_seen_path)).except(suite::LOOT_TAKEN).values.sort).to eq([1, suite::LOOT_SAME + 1, suite::LOOT_SAME + 1])
        expect(suite.loot_hear(same, heard)).to be_nil
        expect(Array.new(suite::LOOT_SAME) { suite.loot_hear(other, heard) }).to eq(([other] * (suite::LOOT_SAME - 1)) + [nil])
        suite.loot_stop
        File.write(suite.loot_seen_path, 'not json') # (a file that cannot be read counts from nothing)
        expect(suite.loot_hear(same, heard)).to equal(same)
      ensure
        suite.settings['battle-flavor'] = false
        LodeFilters.combat_filter_mode = 'off'
      end

      it 'keeps what two LODEs learn at the same time, and a line one of them cleared stays cleared when the other saves' do
        allow(suite).to receive_messages(loot_creature?: true, loot_seen_path: File.join(Dir.mktmpdir('lode-seen'), 'lode', suite::LOOT_SEEN_FILE))
        allow(suite).to receive(:sleep)
        suite.settings.merge!('battle-loot' => false, 'battle-flavor' => true)
        LodeFilters.combat_filter_mode = 'all'
        vars = %i[@loot_seen @loot_base @loot_clear_at @loot_clear_looked @loot_seen_new @loot_seen_at @loot_clear_owed]
        as = ->(state) { vars.to_h { |v| [v, suite.instance_variable_get(v)] }.tap { vars.each { |v| suite.instance_variable_set(v, state[v]) } } }
        line = ->(does) { "<pushBold/>A #{bold.('cave troll').delete_prefix('<pushBold/>')} #{does}.\r\n" }
        plain = ->(does) { "A cave troll #{does}." }
        learn = ->(does, times = suite::LOOT_SAME + 1) { times.times { suite.loot_hear(line.(does), heard) } }
        on_disk = -> { JSON.parse(File.read(suite.loot_seen_path)).except(suite::LOOT_TAKEN) }
        as.call({})
        suite.loot_seen_rows # the first LODE opens the empty table
        first = as.call({})
        suite.loot_seen_rows # ... and so does the second, before either has written
        learn.call('yawns')
        suite.loot_seen_save
        second = as.call(first)
        learn.call('scratches its ear')
        suite.loot_seen_save
        expect(on_disk.call.keys).to contain_exactly(plain.('yawns'), plain.('scratches its ear'))
        expect(suite.loot_seen_rows.map(&:first)).to contain_exactly(plain.('yawns'), plain.('scratches its ear')) # the other's lines are known here now
        # a line both saw is counted once for each time it was seen, up to the count and no further
        learn.call('sniffs the air', 2)
        first = as.call(second)
        learn.call('sniffs the air', 2)
        suite.loot_seen_save
        second = as.call(first)
        suite.loot_seen_save
        expect(on_disk.call[plain.('sniffs the air')]).to eq(4)
        # the first clears a line and cannot tell the others: nothing is written, the line stays cleared here, and the next write that works tells them
        refuse = suite::LOOT_CLEAR_FILE
        allow(File).to receive(:rename).and_wrap_original { |m, from, to| refuse && to.end_with?(refuse) ? raise(Errno::EACCES) : m.call(from, to) }
        told = -> { JSON.parse(File.read(suite.loot_clear_path)).flat_map { |one| Array(one['lines']) } }
        expect(suite.loot_seen_clear('lines' => [plain.('yawns')])).to eq(1)
        expect([suite.instance_variable_get(:@loot_clear_told), on_disk.call.key?(plain.('yawns'))]).to eq([false, true])
        suite.loot_seen_save
        expect(suite.loot_seen_rows.map(&:first)).not_to include(plain.('yawns')) # (not back from the file)
        refuse = nil
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('yawns')), told.call, suite.instance_variable_get(:@loot_clear_owed)]).to eq([false, [plain.('yawns')], []])
        first = as.call(second)
        learn.call('growls', 1)
        suite.loot_seen_save
        expect(on_disk.call.keys).to contain_exactly(plain.('scratches its ear'), plain.('sniffs the air'), plain.('growls'))
        expect(suite.loot_seen_rows.map(&:first)).not_to include(plain.('yawns'))
        # the lock held by another LODE: nothing is written, and the next turn tries again
        held = File.open("#{suite.loot_seen_path}.lock", File::RDWR | File::CREAT)
        held.flock(File::LOCK_EX)
        learn.call('stretches', 1)
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('stretches')), suite.instance_variable_get(:@loot_seen_new)]).to eq([false, true])
        held.flock(File::LOCK_UN)
        held.close
        suite.loot_seen_save
        expect(on_disk.call).to have_key(plain.('stretches'))
        # a clear while the lock is held writes nothing: the next write takes the line out and tells the others
        held = File.open("#{suite.loot_seen_path}.lock", File::RDWR | File::CREAT)
        held.flock(File::LOCK_EX)
        expect(suite.loot_seen_clear('lines' => [plain.('stretches')])).to eq(1)
        expect([on_disk.call.key?(plain.('stretches')), suite.instance_variable_get(:@loot_clear_told)]).to eq([true, false])
        held.flock(File::LOCK_UN)
        held.close
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('stretches')), suite.loot_seen_rows.map(&:first).include?(plain.('stretches')), told.call.include?(plain.('stretches'))]).to eq([false, false, true])
        # a clear that was told while the table could not be written: whichever LODE writes next takes the line out
        refuse = suite::LOOT_SEEN_FILE
        expect(suite.loot_seen_clear('lines' => [plain.('growls')])).to eq(1)
        expect([on_disk.call.key?(plain.('growls')), suite.instance_variable_get(:@loot_clear_told), suite.instance_variable_get(:@loot_seen_new)]).to eq([true, true, true])
        refuse = nil
        mine = as.call({}) # (a LODE begun now reads the file that still has the line, and does not hide it)
        expect(suite.loot_seen_rows.map(&:first)).not_to include(plain.('growls'))
        as.call(mine)
        second = as.call(first)
        learn.call('hums', 1)
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('growls')), on_disk.call.key?(plain.('hums'))]).to eq([false, true])
        expect(suite.loot_seen_disk).not_to have_key(suite::LOOT_TAKEN) # (the time kept in the file is no line)
        first = as.call(second)
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('growls')), suite.loot_seen_rows.map(&:first).include?(plain.('growls'))]).to eq([false, false])
        # another LODE cleared a line this one has counted: with the list of clears unreadable, once or
        # twice, nothing is written and the line does not come back; what else was counted is kept
        [1, 2].each do |fails|
          mine_says = "coughs#{'s' * fails}"
          also_says = "sneezes#{'s' * fails}"
          learn.call(mine_says, 6)
          suite.loot_seen_save
          here = as.call({})
          suite.loot_seen_clear('lines' => [plain.(mine_says)])
          as.call(here)
          learn.call(mine_says, 1)
          learn.call(also_says, 2)
          left = fails
          allow(File).to receive(:read).and_wrap_original do |m, path, *rest|
            raise Errno::EACCES if path == suite.loot_clear_path && (left -= 1) >= 0

            m.call(path, *rest)
          end
          fails.times do
            suite.loot_seen_save
            expect([on_disk.call.key?(plain.(mine_says)), on_disk.call.key?(plain.(also_says)), suite.instance_variable_get(:@loot_seen_new)]).to eq([false, false, true])
          end
          suite.loot_seen_save
          expect([on_disk.call.key?(plain.(mine_says)), on_disk.call[plain.(also_says)]]).to eq([false, 2])
        end
        # the second look at the clears unreadable, the first one fine: nothing is written either
        learn.call('gargles', 2)
        reads = 0
        allow(File).to receive(:read).and_wrap_original do |m, path, *rest|
          raise Errno::EACCES if path == suite.loot_clear_path && (reads += 1) == 2

          m.call(path, *rest)
        end
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('gargles')), suite.instance_variable_get(:@loot_seen_new)]).to eq([false, true])
        # at the end there is no next turn: a read refused once is tried again at once
        reads = 1
        kept = as.call({})
        as.call(kept)
        suite.loot_stop
        expect(on_disk.call[plain.('gargles')]).to eq(2)
        as.call(kept)
        # one LODE is about to write six sightings when another clears that line: it is not written back
        learn.call('paces')
        other = first
        once = true
        allow(suite).to receive(:loot_locked).and_wrap_original do |m, &work|
          if once
            once = false
            mine = as.call(other) # (the other gets in between the look and the lock)
            suite.loot_seen_clear('lines' => [plain.('paces')])
            other = as.call(mine)
          end
          m.call(&work)
        end
        suite.loot_seen_save
        allow(suite).to receive(:loot_locked).and_call_original
        expect([on_disk.call.key?(plain.('paces')), suite.loot_seen_rows.map(&:first).include?(plain.('paces'))]).to eq([false, false])
        fresh = as.call({}) # a LODE begun now does not hide it either
        expect(suite.loot_seen_rows.map(&:first)).not_to include(plain.('paces'))
        as.call(fresh)
        # a table that is there and cannot be read now is not written over, nor is the list of clears
        deny = nil
        allow(File).to receive(:read).and_wrap_original { |m, *args, **more| deny && args[0].to_s.end_with?(deny) ? raise(Errno::EACCES) : m.call(*args, **more) }
        kept = on_disk.call
        learn.call('snorts', 1)
        deny = suite::LOOT_SEEN_FILE
        suite.loot_seen_save
        deny = nil
        expect([on_disk.call, suite.instance_variable_get(:@loot_seen_new)]).to eq([kept, true])
        suite.loot_seen_save
        expect(on_disk.call).to eq(kept.merge(plain.('snorts') => 1))
        before_told = told.call
        deny = suite::LOOT_CLEAR_FILE
        expect(suite.loot_seen_clear('lines' => [plain.('snorts')])).to eq(1)
        deny = nil
        expect([told.call, on_disk.call.key?(plain.('snorts')), suite.instance_variable_get(:@loot_clear_told)]).to eq([before_told, true, false])
        suite.loot_seen_save
        expect([told.call, on_disk.call.key?(plain.('snorts'))]).to eq([before_told + [plain.('snorts')], false])
        # a line counted while the table is written is in the next write
        once = true
        allow(suite).to receive(:loot_write).and_wrap_original { |m, *args| (once && (once = false).nil?) || learn.call('blinks', 1) if once; m.call(*args) }
        learn.call('purrs', 1)
        suite.loot_seen_save
        expect([on_disk.call.key?(plain.('blinks')), suite.loot_seen_rows.to_h[plain.('blinks')], suite.instance_variable_get(:@loot_seen_new)]).to eq([false, 1, true])
        suite.loot_seen_save
        expect(on_disk.call[plain.('blinks')]).to eq(1)
      ensure
        held&.close unless held&.closed?
        suite.settings['battle-flavor'] = false
        LodeFilters.combat_filter_mode = 'off'
        (vars + %i[@loot_clear_told]).each { |v| suite.instance_variable_set(v, nil) }
      end

      it 'lists the repeated lines and clears them: all, the line picked, or every line that names a word, in every LODE on the computer' do
        allow(suite).to receive_messages(loot_creature?: true, loot_seen_path: File.join(Dir.mktmpdir('lode-seen'), 'lode', suite::LOOT_SEEN_FILE))
        said = []
        allow(suite).to receive(:msg) { |t| said << t }
        allow(suite).to receive(:respond) { |t| said << t }
        suite.settings.merge!('battle-loot' => false, 'battle-flavor' => true)
        LodeFilters.combat_filter_mode = 'all'
        line = ->(name, rest) { "<pushBold/>A #{bold.(name).delete_prefix('<pushBold/>')} #{rest}\r\n" }
        [['cave troll', 'scratches its ear.'], ['cave troll', 'yawns widely.'], ['gorefrost golem', 'creaks in the cold.']].each { |name, rest| 7.times { suite.loot_hear(line.(name, rest), heard) } }
        expect(suite.loot_seen_view).to include(total: 3, out: 3, on: true, combat: true)
        suite.loot_seen_save
        stale = JSON.parse(File.read(suite.loot_seen_path)).except(suite::LOOT_TAKEN) # what another LODE still holds
        suite.seen_event(:word, 'golem')
        expect(suite.loot_seen_rows.map(&:first)).to eq(['A cave troll scratches its ear.', 'A cave troll yawns widely.'])
        golem = line.('gorefrost golem', 'creaks in the cold.')
        expect(suite.loot_hear(golem, heard)).to equal(golem) # shows again, and counts from none
        mine = %i[@loot_seen @loot_clear_at].map { |v| suite.instance_variable_get(v) }
        # the other LODE writes its whole table after the clearing: the cleared line does not come back
        suite.instance_variable_set(:@loot_seen, stale.dup)
        suite.instance_variable_set(:@loot_clear_at, mine[1] - 10)
        suite.loot_seen_save
        expect(JSON.parse(File.read(suite.loot_seen_path)).except(suite::LOOT_TAKEN).keys).to contain_exactly('A cave troll scratches its ear.', 'A cave troll yawns widely.')
        suite.instance_variable_set(:@loot_seen, mine[0])
        suite.instance_variable_set(:@loot_clear_at, mine[1])
        # the review: a line picked, a word too short, part of a word
        suite.dialog_open('repeated')
        d = suite.instance_variable_get(:@dialog)
        expect(suite.dialog_view[:seen]).to include(total: 3)
        suite.seen_event(:line)
        expect(d[:error]).to be(true)
        # the line as it was picked, whatever row it has by the time of the click
        d[:sel] = 0
        suite.seen_event(:pick, suite.loot_seen_rows.find { |text, _| text.include?('yawns') }.first)
        # the page marks that line and no other, and nothing once it is gone from the list
        view = suite.dialog_view
        expect(view[:seen][:rows][view[:sel]].first).to include('yawns')
        expect(view[:line]).to include('yawns')
        d[:line] = 'A line nobody counted.'
        expect(suite.dialog_view).to include(sel: nil, line: nil)
        suite.seen_event(:pick, suite.loot_seen_rows.find { |text, _| text.include?('yawns') }.first)
        suite.seen_event(:line)
        expect(d).to include(sel: nil, error: false)
        expect(suite.loot_seen_rows.map(&:first)).to eq(['A cave troll scratches its ear.', 'A gorefrost golem creaks in the cold.'])
        suite.seen_event(:word, 'go')
        expect(d[:error]).to be(true)
        suite.seen_event(:word, 'rol')
        expect(suite.loot_seen_rows.size).to eq(2)
        # the typed command, for a front end without the window
        suite.instance_variable_set(:@dialog, nil)
        suite.seen_command('')
        expect(said.join("\n")).to include('scratches its ear').and include('2 counted')
        said.clear
        suite.seen_command('golem') # a name lists its lines, which reaches what the lists leave out
        expect(said.join("\n")).to include('creaks in the cold').and(satisfy { |s| !s.include?('scratches its ear') })
        suite.seen_command('clear golem') # a name clears its lines only
        expect(suite.loot_seen_rows.map(&:first)).to eq(['A cave troll scratches its ear.'])
        # a clear that cannot be told to the others is still done here, and says so; a time that cannot be is not read
        allow(File).to receive(:rename).and_wrap_original { |m, from, to| to.end_with?(suite::LOOT_CLEAR_FILE) ? raise(Errno::EACCES) : m.call(from, to) }
        allow(suite).to receive(:sleep)
        said.clear
        suite.seen_command('clear troll')
        expect(said.join("\n")).to include('1 line cleared').and include('could not be told now')
        expect(suite.loot_seen_rows).to eq([])
        allow(File).to receive(:rename).and_call_original
        File.write(suite.loot_clear_path, JSON.generate([{ 'at' => 1e300, 'all' => true }]))
        expect(suite.loot_clears_read).to eq([])
        suite.seen_command('clear all')
        expect(suite.loot_seen_rows).to eq([])
        expect(JSON.parse(File.read(suite.loot_seen_path)).except(suite::LOOT_TAKEN)).to eq({})
        expect('*lode repeated clear gorefrost golem').to match(suite::REPEATED_CMD)
        expect(suite::DIALOG_TITLES).to include('repeated')
      ensure
        suite.settings['battle-flavor'] = false
        LodeFilters.combat_filter_mode = 'off'
        %i[@loot_seen @loot_clear_at @loot_clear_looked @loot_seen_new @dialog].each { |v| suite.instance_variable_set(v, nil) }
      end

      it 'listens only while BATTLE shows with one of them on, after the last-actions listener and ahead of the filter' do
        shown = { rects: { 'battle' => [0, 0, 600, 200] } }
        expect(suite.loot_wanted?(shown)).to be(true)
        expect(suite.loot_wanted?({ rects: { 'room' => [0, 0, 600, 200] } })).to be(false)
        suite.settings['battle-loot'] = false
        expect(suite.loot_wanted?(shown)).to be(false)
        suite.settings['battle-arrivals'] = true
        expect(suite.loot_wanted?(shown)).to be(true)
        added = nil
        stub_const('DownstreamHook', class_double('DownstreamHook', remove: nil).tap { |hooks| allow(hooks).to receive(:add) { |name, _hook, **how| added = [name, how] } })
        suite.loot_start(heard)
        expect(added).to eq([suite::LOOT_HEARS, { priority: suite.story_hook_priority + 1, persist: false }]) # the last before the story's own
        expect(suite::BATTLE_KEYS).to include(*suite::LOOT_KEYS.keys)
      end

      it 'draws a find over the creature it came from, where that one last stood, and the others at the top right' do
        suite.battle_spot(4711, { x: 100, w: 80, top: 40 }, [110, 60, 60, 60])
        finds = [{ kind: 'item', text: '+1 crystal wand', id: '4711', got: true }, { kind: 'silver', text: '163 silver', id: '4711' }, { kind: 'item', text: 'old boot', id: '9' }]
        l = suite.battle_loot(finds, 200, 400, 14, 300, suite.instance_variable_get(:@battle_spots))
        words = l.select { |ly| ly[:kind] == :label }
        expect(words.map { |ly| ly[:text] }).to eq(['+1 crystal wand', '163 silver', 'old boot'])
        expect(words.map { |ly| ly[:emphasis] }).to eq(%i[strong normal normal])
        ink = suite::BATTLE_LOOT_INK # white where it lies, yellow once you hold it, silver and items alike
        expect(words.map { |ly| ly[:foreground] }).to eq([ink[:got], ink[:found], ink[:found]])
        over = words.first(2)
        expect(over.map { |ly| ly[:x] + (ly[:w] / 2) }).to all(be_within(3).of(200 + 100 + 40)) # centred on the creature's place
        expect(over.map { |ly| ly[:y] }).to eq([60, 60 + suite.row_px]) # from the top of its picture down, the newest first
        expect(words.last[:x] + words.last[:w]).to be_within(5).of(596) # the creature that was never drawn: the corner
        expect(l.last).to include(kind: :region, key: 'tip_battle_loot')
        expect(suite.battle_loot(finds, 200, 400, 14, 300, nil).select { |ly| ly[:kind] == :label }.map { |ly| ly[:y] }).to eq([16, 16 + suite.row_px, 16 + (suite.row_px * 2)])
        # one that stood at the edge stays inside the side
        suite.battle_spot(4712, { x: 380, w: 20, top: 40 }, nil)
        edge = suite.battle_loot([{ kind: 'item', text: 'a very long name of a thing found', id: '4712' }], 200, 400, 14, 300, suite.instance_variable_get(:@battle_spots))
        expect(edge.reject { |ly| ly[:kind] == :region }).to all(satisfy { |ly| ly[:x] >= 200 && ly[:x] + ly[:w] <= 600 })
      end

      it 'draws them over the creatures at the top right, inside the part, and not at all with nothing found' do
        draw = ->(loot, w = 600) { suite.l6_part_layers('battle', { battle: { list: [], hits: {}, names: true, health: 'numbers', loot: loot } }, spec.art, w, 200) }
        none = draw.(nil)
        l = draw.(suite.loot_test)
        mine = l - none
        expect(mine.select { |ly| ly[:kind] == :label }.map { |ly| ly[:text] }).to eq(['15 minute Urchin Guide Access', '+1 green starstone', '732 silver'])
        expect(suite.battle_loot(suite.loot_test, 0, 600, 14, 200).select { |ly| ly[:kind] == :label }.map { |ly| ly[:foreground] }.uniq.size).to eq(3) # a boost, an item and silver each in its own
        expect(mine.find { |ly| ly[:kind] == :region }).to include(key: 'tip_battle_loot', label: 'Found: 15 minute Urchin Guide Access, +1 green starstone, 732 silver')
        expect(mine.find { |ly| ly[:kind] == :region }).not_to include(:activates)
        boxes = mine.reject { |ly| ly[:kind] == :region }
        expect(boxes).to all(satisfy { |ly| ly[:x] >= 300 && ly[:x] + ly[:w] <= 600 && ly[:y] >= suite.title_px })
        narrow = draw.(suite.loot_test, 120) - draw.(nil, 120)
        expect(narrow.reject { |ly| ly[:kind] == :region }).to all(satisfy { |ly| ly[:x] >= 0 && ly[:x] + ly[:w] <= 120 })
        expect(draw.([], 600)).to eq(none)
      end
    end

    it 'knows as flares the barbs in any colour and the shadows that answer an attack, never something striking you' do
      made = LodeFilters.load_flare_filter_patterns
      flare = ->(line) { line !~ LodeFilters::NOT_A_FLARE && made.any? { |pattern| line =~ pattern } }
      creature = '<pushBold/>a <a exist="4711" noun="golem">gorefrost golem</a><popBold/>'
      ["Light grey barbs uncoil from the shadows nearby and lash out at #{creature}!", "<crtrStatus exist=\"4711\"/>Fiery red barbs uncoil from the shadows nearby and lash out at #{creature}!",
       'Shadows ripple across your umbrous wings as the attack slips past you, coiling back outward in a hungry, retaliatory lash.',
       "Tendrils of darkness lurch forward, striking #{creature}!  The golem appears to be afflicted with lingering shadow!",
       'The restless shadows surrounding your umbrous wings withdraw, slipping back into stillness.'].each { |line| expect(flare.(line)).to be(true), line }
      ['Light grey barbs uncoil from the shadows nearby and lash out at you!', 'Tendrils of darkness lurch forward, striking you!', "Living earth erupts around #{creature}!",
       'Your strength swells and you are fortified by the absorbed energy!', 'Shadows ripple across the floor.'].each { |line| expect(flare.(line)).to be(false), line }
      # COMBAT ALL and YOU hide all six, with the flare filter off too
      own = LodeFilters::COMBAT_OWN_PROCS
      ['Light grey barbs uncoil from the shadows nearby and lash out at a gorefrost golem!', 'Living earth erupts around a gorefrost golem!',
       'Your strength swells and you are fortified by the absorbed energy!', 'The restless shadows surrounding your umbrous wings withdraw, slipping back into stillness.',
       'Shadows ripple across your umbrous wings as the attack slips past you, coiling back outward in a hungry, retaliatory lash.',
       'Tendrils of darkness lurch forward, striking a gorefrost golem!  The gorefrost golem appears to be afflicted with lingering shadow!'].each { |line| expect(line).to match(own), line }
      ['Living earth erupts around you!', 'Tendrils of darkness lurch forward, striking you!', 'A gorefrost golem is held fast by the living earth!'].each { |line| expect(line).not_to match(own), line }
    end

    it 'has one of each for BATTLE\'s test, and looks a spell up in Lich\'s list once' do
      expect(suite.acts_test.map { |act| act[:kind] }).to eq(%w[as cs heal buff hard])
      suite.settings['battle-doll-actions'] = '2'
      expect(suite.acts_test.size).to eq(2)
      expect(Spell).to receive(:[]).with('Spirit Shield').once.and_call_original
      expect([suite.acts_spell_type('Spirit Shield'), suite.acts_spell_type('Spirit Shield'), suite.acts_spell_type(nil), suite.acts_spell_type('')]).to eq(['defense', 'defense', nil, nil])
    end
  end

  describe 'the creatures\' own pictures in CREATURES' do
    let(:src) { spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png') }
    let(:arts) { { 'cave_troll' => ['cave_troll.png', 360, 300], 'gigas_shield_maiden' => ['gigas_shield-maiden.png', 200, 360] } }
    let(:troll) { spec.busy_model[:suite][:creatures][:list].first.merge(badges: [], statuses: []) }

    before { allow(suite::BattleArt).to receive(:all).and_return(arts) }

    around do |example|
      was = suite.settings['creature-pictures']
      example.run
    ensure
      suite.settings['creature-pictures'] = was
    end

    def row(cr, width = 300)
      layers = []
      opts = suite::L3_WIDE.merge(col_w: width)
      suite.in_window('creatures') { suite.creature_row(layers, src, cr, 0, suite.cr_h(opts[:creature_h]), opts) }
      layers
    end

    def face(layers) = layers.find { |ly| ly[:kind] == :image && ly[:src].to_s.include?('/creatures/') }

    it 'draws a creature\'s picture where its sign was: whole, in the same square, standing on its floor' do
      px = suite.in_window('creatures') { suite.list_px(:creatures) }
      sign = row(troll).find { |ly| ly[:kind] == :image }
      pic = face(row(troll.merge(art: 'cave_troll')))
      expect(sign[:src]).not_to include('/creatures/')
      expect(pic).to include(src: '/data/creatures/cave_troll.png', opacity: 1.0)
      expect(pic.values_at(:w, :h)).to eq([px + 1, ((px + 1) * 300 / 360.0).round]) # as wide as the square, its shape kept
      expect(pic[:x]).to eq(sign[:x])
      expect(pic[:y] + pic[:h]).to eq(sign[:y] + sign[:h]) # on the floor of the square
      tall = face(row(troll.merge(art: 'gigas_shield_maiden')))
      expect(tall[:src]).to eq('/data/creatures/gigas_shield-maiden.png') # each its own
      expect(tall[:h]).to eq(px + 1)
      expect(tall[:x] + (tall[:w] / 2.0)).to be_within(1).of(sign[:x] + (sign[:w] / 2.0)) # a narrow one in the middle of it
      with = row(troll.merge(art: 'cave_troll'))
      expect(with.size).to eq(row(troll).size) # one for the other: the row holds no more than it did
      expect(with.reject { |ly| ly[:kind] == :image }).to eq(row(troll).reject { |ly| ly[:kind] == :image }) # and nothing else moves
    end

    it 'keeps the sign for one with no picture, one whose picture is gone, and a page that has no pictures' do
      expect(face(row(troll))).to be_nil
      expect(face(row(troll.merge(art: 'unheard_of')))).to be_nil
      expect(row(troll.merge(art: 'unheard_of'))).to eq(row(troll))
      none = []
      plain = []
      suite.in_window('creatures') { suite.creature_row(none, src.except(:prefix), troll.merge(art: 'cave_troll'), 0, 26, suite::L3_WIDE.merge(col_w: 300)) }
      suite.in_window('creatures') { suite.creature_row(plain, src.except(:prefix), troll, 0, 26, suite::L3_WIDE.merge(col_w: 300)) }
      expect(face(none)).to be_nil
      expect(none).to eq(plain) # drawn as one with no picture is
      small = []
      suite.creature_face(small, src, troll.merge(art: 'cave_troll'), 4, 4, 0)
      expect(small.select { |ly| ly[:src].to_s.include?('cave_troll') }).to be_empty # no room: no picture
    end

    it 'fades a dead one, and leaves the pictures out of the text look' do
      expect(face(row(troll.merge(art: 'cave_troll', dead: true, icon: 'skull.dead')))).to include(opacity: suite::BATTLE_DEAD_FADE)
      allow(suite).to receive(:text_mode?).and_return(true)
      expect(row(troll.merge(art: 'cave_troll')).select { |ly| ly[:kind] == :image }).to be_empty
    end

    it 'is in the target row too, as large as that row shows its sign' do
      draw = lambda do |cr, w|
        layers = []
        suite.in_window('creatures') { suite.target_row(layers, src, cr.merge(target: true), 0, w) }
        layers
      end
      sign = draw.(troll, 300).find { |ly| ly[:kind] == :image }
      pic = face(draw.(troll.merge(art: 'gigas_shield_maiden'), 300))
      expect(pic[:h]).to eq(sign[:h])
      expect(pic[:h]).to eq(suite::TARGET_PX)
      expect(pic[:y]).to eq(sign[:y])
      expect(face(draw.(troll.merge(art: 'cave_troll'), 110))[:w]).to be < suite::TARGET_PX # a narrow part: smaller, as the sign is
      expect(draw.(troll.merge(art: 'cave_troll'), 40).select { |ly| ly[:w] }.map { |ly| ly[:w] }.min).to be >= 0
    end

    describe 'as a setting' do
      let(:npc) { ->(id, name, status = nil) { double(id: id, name: name, noun: name.split.last, status: status) } }

      before do
        allow(suite).to receive(:save_settings)
        stub_const('Lode::GameObj', double(npcs: [npc.(1, 'cave troll'), npc.(2, 'cave troll', 'dead'), npc.(3, 'grey orc')], targets: [npc.(1, 'cave troll'), npc.(3, 'grey orc')], loot: []))
        stub_const('Lode::XMLData', double(current_target_id: '1'))
        allow(suite).to receive_messages(creature_window: nil, bounty_lines: [[], nil], creature_record: nil, creature_statuses: [])
        suite.instance_variable_set(:@battle_kinds, nil)
      end

      after { suite.instance_variable_set(:@battle_kinds, nil) }

      it 'gives each creature of the list the picture BATTLE has for it, the dead too, until it is turned off' do
        suite.settings.delete('creature-pictures') # settings saved before there was the switch: on
        expect(suite.creatures_state[:list].first[:art]).to eq('cave_troll')
        suite.settings['creature-pictures'] = true
        expect(suite.creatures_state[:list].map { |cr| [cr[:id], cr[:dead], cr[:art]] }).to eq([['1', false, 'cave_troll'], ['3', false, nil], ['2', true, 'cave_troll']])
        suite.dialog_handle([:dialog, :creature_pictures, false])
        expect(suite.settings['creature-pictures']).to be(false)
        expect(suite.creatures_state[:list].map { |cr| cr[:art] }).to eq([nil, nil, nil])
        suite.dialog_handle([:dialog, :creature_pictures, true])
        expect(suite.creatures_state[:list].first[:art]).to eq('cave_troll')
        expect(suite).to have_received(:save_settings).at_least(:twice)
        expect(suite::DEFAULT_SETTINGS['creature-pictures']).to be(true)
      end

      it 'lists the creatures without pictures where looking one up fails' do
        suite.settings['creature-pictures'] = true
        allow(suite).to receive(:battle_kind).and_raise('no')
        allow(suite).to receive(:debug)
        expect(suite.creatures_state[:list].map { |cr| [cr[:id], cr[:art]] }).to eq([['1', nil], ['3', nil], ['2', nil]])
      end

      it 'is a switch in the part\'s menu and in SETTINGS, goes back on with the part, and is not on the simple page' do
        suite.settings['creature-pictures'] = true
        press = lambda do
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['creatures'], {})
          btn = tb.build.each.find { |c| c.props[:key] == 'cr_pics' }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [btn.props[:indicator].to_s, btn.props[:checked], btn.props[:label], events.pop(true)]
        end
        expect(press.()).to eq(['check', true, 'Creature pictures', [:dialog, :creature_pictures, false]])
        suite.settings['creature-pictures'] = false
        expect(press.()).to eq(['check', false, 'Creature pictures', [:dialog, :creature_pictures, true]])
        suite.settings.delete('creature-pictures')
        expect(press.()[1]).to be(true)
        allow(suite::BattleArt).to receive(:left_owed).and_return([0, 0])
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('creature-pictures')
        pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], [*sec[:fields]].map { |f| f[:key] }] }
        expect(pages['Creatures']).to include('creature-pictures')
        allow(suite).to receive(:msg)
        suite.part_reset('creatures')
        expect(suite.settings['creature-pictures']).to be(true)
        expect('cr_pics').to match(suite::SIMPLE_MENU_SKIP)
      end
    end
  end

  describe 'wounds that bleed, and wounds that are bandaged' do
    let(:src) { spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png') }
    let(:shown) { { rects: { 'doll' => [0, 0, 94, 182] } } }
    let(:health) do
      ['<output class="mono"/>',
       'You have the following injuries: <d cmd="cure back">deep gashes and serious bleeding from your back</d> and <d cmd="cure nerves">a case of sporadic convulsions</d>.',
       'You have the following scars: a very difficult time with muscle control.',
       '',
       'Bleeding:',
       'Someone enters.',
       'Area         Health per Round         Bandaged         Can Tend?         Tend Time',
       '----------------------------------------------------------------------------------',
       "<d cmd='tend Somebody back'>Back</d>                 1                   No               Yes                3s   ",
       "<d cmd='tend Somebody right arm'>Right arm</d>         0 of 4                2010s          \r\n", # bandaged, as the game writes it
       'Abdomen              12                  No               No                 -',
       'Tail                 2                   No               Yes                3s',
       '',
       '                             Base  Enhanced',
       '     Maximum Health Points:   175       <pushBold/>315<popBold/>',
       '   Remaining Health Points:   315',
       '<output class=""/>',
       '<prompt time="1798749992">&gt;</prompt>']
    end
    let(:rows) do
      { 'back' => { rate: 1, bandaged: false, tend: true, time: '3s' }, 'rightArm' => { rate: 0, bandaged: true, tend: false, time: nil },
        'abdomen' => { rate: 12, bandaged: false, tend: false, time: '-' } }
    end
    let(:vars) { %i[@bleed @bleed_sig @bleed_asked @bleed_sent @bleed_news @bleed_block @bleed_heard @bleed_read @bleed_others @bleed_due] }

    around do |example|
      was = suite.settings.slice('doll-bleed', 'doll-click', 'battle-doll')
      vars.each { |v| suite.instance_variable_set(v, nil) }
      example.run
    ensure
      suite.settings.merge!(was)
      %w[doll-bleed doll-click battle-doll].each { |k| suite.settings.delete(k) unless was.key?(k) }
      vars.each { |v| suite.instance_variable_set(v, nil) }
    end

    describe 'read from a HEALTH' do
      it 'takes each row of the table: how fast it bleeds, whether it is bandaged, whether you can tend it, and how long that takes' do
        expect(suite.bleed_read(health)).to eq(rows) # (a line of the room between them, and an area LODE does not know, are passed over)
      end

      it 'reads a bandaged wound as the game writes it: what still bleeds of what did, a time, and nothing after' do
        table = ->(row) { ['<output class="mono"/>', 'Bleeding:', health[6], health[7], row, '', '     Maximum Health Points:   235       235'] }
        bound = "<d cmd='tend Somebody right arm'>Right arm</d>         0 of 3                2010s          "
        expect(suite.bleed_read(table.(bound))).to eq('rightArm' => { rate: 0, bandaged: true, tend: false, time: nil })
        expect(suite.bleed_read(table.('Right arm         1 of 3                2010s'))).to eq('rightArm' => { rate: 1, bandaged: true, tend: false, time: nil })
        expect(suite.bleed_read(table.('Right arm            3                   No               Yes                3s   '))).to eq('rightArm' => { rate: 3, bandaged: false, tend: true, time: '3s' })
        expect(suite.bleed_read(table.('Right arm            4                   Yes              No                 27s'))['rightArm']).to include(bandaged: true, tend: false, time: '27s')
        expect(suite.bleed_read(table.('Right arm         0 of 3'))).to eq({}) # not a row: nothing says whether it is bandaged
        expect(suite.bleed_read(table.('Right arm         0 of 3                soon'))).to eq({})
      end

      it 'knows a HEALTH with no table (nothing bleeds) from lines that are no HEALTH' do
        none = health.reject.with_index { |_, i| i.between?(4, 11) }
        expect(suite.bleed_read(none)).to eq({})
        expect(suite.bleed_read(health.first(12))).to be_nil # cut off before its end
        expect(suite.bleed_read(['<output class="mono"/>', 'Level: 100', '<output class=""/>'])).to be_nil
        expect(suite.bleed_read(nil)).to be_nil
        expect(suite.bleed_read([health.join("\n")])).to eq(rows) # all of it in one piece
      end

      it 'reads every HEALTH that goes by, a line at a time, whoever asked for it' do
        health.first(14).each { |line| suite.bleed_hear(line) }
        expect(suite.instance_variable_get(:@bleed)).to be_nil # not until its end
        suite.bleed_hear(health[14])
        expect(suite.instance_variable_get(:@bleed)).to eq(rows)
        expect(suite.instance_variable_get(:@bleed)).to be_frozen
        expect(suite.instance_variable_get(:@bleed_block)).to be_nil # and it is done with that list
        health.drop(15).each { |line| suite.bleed_hear(line) }
        none = health.reject.with_index { |_, i| i.between?(4, 11) }
        none.each { |line| suite.bleed_hear(line) }
        expect(suite.instance_variable_get(:@bleed)).to eq({}) # healed
      end

      it 'leaves what it knows at other lists in the same type, and at one that never ends' do
        suite.bleed_take(rows)
        ['<output class="mono"/>', 'Bleeding:', health[8], '<output class=""/>', '     Maximum Health Points:   175'].each { |line| suite.bleed_hear(line) }
        expect(suite.instance_variable_get(:@bleed)).to eq(rows) # the list was shut before a HEALTH's end came
        (['<output class="mono"/>'] + Array.new(suite::BLEED_LINES + 5, 'a line') + ['     Maximum Health Points:   175']).each { |line| suite.bleed_hear(line) }
        expect(suite.instance_variable_get(:@bleed)).to eq(rows)
        suite.bleed_hear('     Maximum Health Points:   175') # and with no list open at all
        expect(suite.instance_variable_get(:@bleed)).to eq(rows)
      end

      it 'notes a wound that was tended, and a bandage that came off, so HEALTH is asked again' do
        expect { suite.bleed_hear('After some effort you manage to stop the bleeding.') }.to change { suite.instance_variable_get(:@bleed_news).to_i }.by(1)
        expect { suite.bleed_hear('After some effort you manage to reduce the bleeding somewhat.') }.to change { suite.instance_variable_get(:@bleed_news).to_i }.by(1)
        expect { suite.bleed_hear('You say, "After some effort you manage to stop the bleeding."') }.not_to(change { suite.instance_variable_get(:@bleed_news).to_i })
        # a bandage that comes off, as the game says it; somebody else's is not yours
        expect { suite.bleed_hear('The bandages on your right leg come loose and you begin to bleed again.') }.to change { suite.instance_variable_get(:@bleed_news).to_i }.by(1)
        expect { suite.bleed_hear('The bandages on your back come loose.') }.to change { suite.instance_variable_get(:@bleed_news).to_i }.by(1)
        expect { suite.bleed_hear("The bandages on Somebody's chest come loose and he begins to bleed again.") }.not_to(change { suite.instance_variable_get(:@bleed_news).to_i })
        expect { suite.bleed_hear('Somebody says, "The bandages on your back come loose."') }.not_to(change { suite.instance_variable_get(:@bleed_news).to_i })
      end
    end

    describe 'asked of the game quietly' do
      let(:me) { { l6: shown, wounds: { 'back' => [2, 0] } } }
      let(:t0) { Time.at(1_900_000_000) }

      before do
        allow(suite).to receive_messages(quiet_job: true, model: me, bleed_icon?: true, bleed_dead?: false)
        stub_const('Lode::Script', double(running?: false))
        allow(LodeCharManager).to receive(:open?).and_return(false)
      end

      def asks = RSpec::Mocks.space.proxy_for(suite).instance_variable_get(:@messages_received).count { |name, *| name == :quiet_job }

      it 'waits for the answer to a command of yours, which can open as a HEALTH does, before it asks' do
        sent_was = $_CLIENTBUFFER_
        $_CLIENTBUFFER_ = [+'look']
        stub_const('Lode::DownstreamHook', double(add: nil, remove: nil))
        start = Time.now
        clock = ->(secs) { allow(Time).to receive(:now).and_return(start + secs) }
        prompt = "<prompt time=\"1\">&gt;</prompt>\r\n"
        clock.(-10)
        suite.bleed_listen(true)
        clock.(0)
        $_CLIENTBUFFER_.push(+'info')
        suite.bleed_ask
        clock.(3) # the game is slow
        suite.bleed_ask
        suite.bleed_hear("<output class=\"mono\"/>\r\n")
        suite.bleed_ask
        expect(suite).not_to have_received(:quiet_job)
        suite.bleed_hear(prompt)
        suite.bleed_ask
        expect(suite).to have_received(:quiet_job).once
        # a prompt that answers nothing right after a command does not pass for its answer
        clock.(40)
        $_CLIENTBUFFER_.push(+'info')
        suite.bleed_ask
        suite.bleed_hear(prompt)
        suite.bleed_ask
        expect(suite).to have_received(:quiet_job).once
        clock.(40 + suite::BLEED_CLEAR + 0.01) # (40 and 40.5 can read a hair less than that apart)
        suite.bleed_ask
        expect(suite).to have_received(:quiet_job).twice
        # a script that sends without a pause holds it up only so long
        clock.(200)
        sent = (0..240).count do |i| # (a minute)
          clock.(200 + (i * 0.25))
          $_CLIENTBUFFER_.push(+'stow')
          before = asks
          suite.bleed_ask
          suite.bleed_hear(prompt)
          asks > before
        end
        expect(sent).to eq(2)
        # what was sent just before LODE began to listen may be on its way still
        clock.(300)
        suite.bleed_listen(false)
        suite.bleed_listen(true)
        before = asks
        suite.bleed_ask
        expect(asks).to eq(before)
        clock.(300 + suite::BLEED_CLEAR + 0.01) # (300 and 300.5 can read a hair less than that apart)
        suite.bleed_ask
        expect(asks).to eq(before + 1)
        # a command for Lich is not waited for, and one that gets no prompt only so long
        before = asks
        clock.(380)
        $_CLIENTBUFFER_.push(+';go2 bank')
        suite.bleed_ask
        expect(asks).to eq(before + 1)
        $_CLIENTBUFFER_.push(+'hookeaten')
        clock.(420)
        suite.bleed_ask
        expect(asks).to eq(before + 1)
        clock.(420 + suite::SENT_ANSWER_SECS)
        suite.bleed_ask
        expect(asks).to eq(before + 2)
      ensure
        $_CLIENTBUFFER_ = sent_was
        allow(Time).to receive(:now).and_call_original
      end

      it 'asks when the bleeding starts, not again while nothing changes, and then every so often while you bleed' do
        suite.bleed_ask(t0)
        expect(suite).to have_received(:quiet_job).once
        suite.bleed_ask(t0 + 1)
        suite.bleed_ask(t0 + suite::BLEED_AGAIN - 1)
        expect(suite).to have_received(:quiet_job).once
        suite.bleed_ask(t0 + suite::BLEED_AGAIN)
        expect(suite).to have_received(:quiet_job).twice
      end

      it 'asks again when your wounds change or one was tended, but never two in a row' do
        suite.bleed_ask(t0)
        allow(suite).to receive(:model).and_return(me.merge(wounds: { 'back' => [2, 0], 'head' => [1, 0] }))
        suite.bleed_ask(t0 + suite::BLEED_GAP - 1)
        expect(suite).to have_received(:quiet_job).once # too soon
        suite.bleed_ask(t0 + suite::BLEED_GAP)
        expect(suite).to have_received(:quiet_job).twice
        suite.bleed_hear('After some effort you manage to stop the bleeding.')
        suite.bleed_ask(t0 + (suite::BLEED_GAP * 2))
        expect(suite).to have_received(:quiet_job).exactly(3).times
        # the marks switched off and on again forget what was read, not when the last one was sent
        last = t0 + (suite::BLEED_GAP * 2)
        suite.bleed_listen(false)
        suite.bleed_listen(true)
        suite.instance_variable_set(:@bleed_others, nil) # (it goes by the real clock)
        suite.bleed_ask(last + 1)
        expect(suite).to have_received(:quiet_job).exactly(3).times
        suite.bleed_ask(last + suite::BLEED_GAP)
        expect(suite).to have_received(:quiet_job).exactly(4).times
        # the computer's clock set back: no second one at once, and the next is not years away
        allow(suite).to receive(:model).and_return(me.merge(wounds: { 'back' => [3, 0] }))
        suite.bleed_ask(last + suite::BLEED_GAP - 1)
        expect(suite).to have_received(:quiet_job).exactly(4).times
        suite.bleed_ask(last - 86_400)
        expect(suite).to have_received(:quiet_job).exactly(5).times
        suite.bleed_ask(last - 86_400 - suite::BLEED_AGAIN)
        expect(suite).to have_received(:quiet_job).exactly(6).times
      ensure
        suite.bleed_listen(false)
      end

      it 'asks once more when the bleeding stops, to learn whether it was bandaged or healed' do
        suite.bleed_ask(t0)
        suite.bleed_take(rows)
        allow(suite).to receive(:bleed_icon?).and_return(false)
        suite.bleed_ask(t0 + 10)
        expect(suite).to have_received(:quiet_job).twice
        suite.bleed_ask(t0 + 500) # and not again while nothing changes: the bandage holds
        expect(suite).to have_received(:quiet_job).twice
      end

      it 'asks nothing while there is no blood and nothing bandaged: nothing bleeds' do
        allow(suite).to receive_messages(bleed_icon?: false, model: me.merge(wounds: { 'head' => [1, 0], 'back' => [0, 3] }))
        suite.bleed_ask(t0)
        expect(suite).not_to have_received(:quiet_job)
        expect(suite.instance_variable_get(:@bleed)).to eq({})
        suite.bleed_take({}) # a HEALTH was read since
        allow(suite).to receive(:model).and_return(me.merge(wounds: { 'head' => [3, 0] })) # a new wound that does not bleed
        suite.bleed_ask(t0 + 60)
        expect(suite).not_to have_received(:quiet_job)
      end

      it 'asks once, until a HEALTH was read, where a wound is deep enough to be one that was bandaged before' do
        allow(suite).to receive_messages(bleed_icon?: false, model: me.merge(wounds: {}))
        suite.bleed_ask(t0) # no wounds yet: nothing bleeds
        expect(suite).not_to have_received(:quiet_job)
        allow(suite).to receive(:model).and_return(me) # a deep one, and no HEALTH read so far
        suite.bleed_ask(t0 + 1)
        suite.bleed_ask(t0 + 100)
        expect(suite).to have_received(:quiet_job).once
      end

      it 'waits while you are dead, in the character manager, or go2 is walking, and asks as soon as it may' do
        allow(suite).to receive(:bleed_dead?).and_return(true)
        suite.bleed_ask(t0)
        allow(suite).to receive(:bleed_dead?).and_return(false)
        allow(LodeCharManager).to receive(:open?).and_return(true)
        suite.bleed_ask(t0 + 1)
        allow(LodeCharManager).to receive(:open?).and_return(false)
        stub_const('Lode::Script', double(running?: true))
        suite.bleed_ask(t0 + 2)
        expect(suite).not_to have_received(:quiet_job)
        stub_const('Lode::Script', double(running?: false))
        allow(suite).to receive(:quiet_job).and_return(false) # another quiet check is still waiting for its answer
        suite.bleed_ask(t0 + 3)
        allow(suite).to receive(:quiet_job).and_return(true)
        suite.bleed_ask(t0 + 4)
        suite.bleed_ask(t0 + 5)
        expect(suite).to have_received(:quiet_job).twice # the one that did not start, and the one that did
      end

      it 'sends HEALTH, hidden, and keeps what it says' do
        allow(suite).to receive(:quiet_job) { |&job| job.call || true }
        stub_const('Lich::Util', double(quiet_command_xml: health))
        suite.bleed_ask(t0)
        expect(Lich::Util).to have_received(:quiet_command_xml).with('health', satisfy { |from| from.match?('<output class="mono"/>') && !from.match?('mono') }, /<prompt time=/)
        expect(suite.instance_variable_get(:@bleed)).to eq(rows)
        stub_const('Lich::Util', double(quiet_command_xml: [])) # no answer in time: what is known stays
        suite.bleed_ask(t0 + suite::BLEED_AGAIN)
        expect(suite.instance_variable_get(:@bleed)).to eq(rows)
      end
    end

    describe 'only while a doll shows them' do
      let(:hooks) { [] }

      before do
        calls = hooks
        stub_const('DownstreamHook', Class.new do
          define_singleton_method(:add) { |name, hook, **how| calls << [:add, name, hook, how] }
          define_singleton_method(:remove) { |name| calls << [:remove, name] }
        end)
      end

      it 'is wanted with the DOLL part, or BATTLE with your doll, and not with the switch off' do
        suite.settings.merge!('doll-bleed' => true, 'battle-doll' => 'right')
        expect(suite.bleed_wanted?(shown)).to be(true)
        expect(suite.bleed_wanted?({ rects: { 'battle' => [0, 0, 600, 200] } })).to be(true)
        expect(suite.bleed_wanted?({ rects: { 'bars' => [0, 0, 600, 200] } })).to be(false)
        suite.settings['battle-doll'] = 'off'
        expect(suite.bleed_wanted?({ rects: { 'battle' => [0, 0, 600, 200] } })).to be(false)
        suite.settings['doll-bleed'] = false
        expect(suite.bleed_wanted?(shown)).to be(false)
        expect(suite::DEFAULT_SETTINGS.values_at('doll-bleed', 'doll-click')).to eq([true, 'auto'])
      end

      it 'listens ahead of what hides lines, passes every line on, and forgets what it knew when nothing shows it' do
        suite.bleed_listen(true)
        suite.bleed_listen(true)
        expect(hooks.map { |call| call[0, 2] }).to eq([[:add, suite::BLEED_HEARS]])
        expect(hooks[0][3]).to eq(priority: suite::BLEED_FIRST, persist: false)
        expect(suite::BLEED_FIRST).to be > 0
        hook = hooks[0][2]
        expect(health.map { |line| hook.call(line) }).to eq(health)
        expect(suite.bleed_state(shown)).to eq(rows)
        allow(suite).to receive(:bleed_hear).and_raise('no')
        expect(hook.call('a line')).to eq('a line') # an error in here costs no line
        suite.settings['doll-bleed'] = false
        expect(suite.bleed_state(shown)).to be_nil
        allow(suite).to receive(:model).and_return({ l6: shown })
        suite.bleed_tick
        expect(hooks.last).to eq([:remove, suite::BLEED_HEARS])
        expect(suite.instance_variable_get(:@bleed)).to be_nil
        suite.bleed_listen(true)
        suite.bleed_stop
        expect(hooks.last).to eq([:remove, suite::BLEED_HEARS])
      end

      it 'is in the model of the page, and ticks with the rest' do
        expect(spec::CODE).to include("bleed: safely('bleeding', nil) { bleed_state(l6) }", "safely('bleeding', nil) { bleed_tick }", 'bleed_stop rescue nil')
      end
    end

    describe 'a click on a wound' do
      let(:me) { spec.busy_model(wounds: { 'back' => [2, 0], 'rightArm' => [2, 0], 'abdomen' => [3, 0], 'head' => [1, 0], 'rightEye' => [1, 0], 'nsys' => [1, 0] }) }

      it 'tends it with first aid for anyone but an Empath, who cures it' do
        suite.settings['doll-click'] = 'auto'
        expect(suite.doll_act('head', me.merge(profession: 'Warrior'))).to eq(['tend my head', 'tend head'])
        expect(suite.doll_act('rightArm', me.merge(profession: 'Cleric'))).to eq(['tend my right arm', 'tend right arm'])
        expect(suite.doll_act('head', me.merge(profession: nil))).to eq(['tend my head', 'tend head'])
        expect(suite.doll_act('head', me.merge(profession: 'Empath'))).to eq(['cure head', 'cure head'])
        expect(suite.doll_act('nsys', me.merge(profession: 'Empath'))).to eq(['cure nerves', 'cure nerves'])
        expect(suite.doll_act('tail', me)).to eq([nil, nil])
      end

      it 'tends only what bleeds and can be tended, once a HEALTH said which, and says why not in the tip' do
        suite.settings['doll-click'] = 'tend'
        m = me.merge(profession: 'Empath', bleed: rows)
        expect(suite.doll_act('back', m)).to eq(['tend my back', 'tend back - bleeding 1 a round, takes 3s'])
        expect(suite.doll_act('rightArm', m)).to eq([nil, 'right arm - bandaged'])
        expect(suite.doll_act('abdomen', m)).to eq([nil, 'abdomen - bleeding 12 a round, beyond your first aid'])
        expect(suite.doll_act('head', m)).to eq([nil, 'head - not bleeding, so there is nothing to tend'])
        expect(suite.doll_act('rightEye', m)).to eq([nil, 'right eye - first aid cannot tend it'])
        expect(suite.doll_act('nsys', m.merge(bleed: nil))).to eq([nil, 'nerves - first aid cannot tend it'])
        again = m.merge(bleed: { 'rightArm' => rows['rightArm'].merge(tend: true) }) # the game says a bandaged one can be tended again
        expect(suite.doll_act('rightArm', again)).to eq(['tend my right arm', 'tend right arm - bandaged'])
        seeping = m.merge(bleed: { 'rightArm' => rows['rightArm'].merge(rate: 1) }) # bandaged, and the bleeding only less
        expect(suite.doll_act('rightArm', seeping)).to eq([nil, 'right arm - bandaged, bleeding 1 a round'])
        expect(suite.doll_act('back', m.merge(bleed: {}))).to eq([nil, 'back - not bleeding, so there is nothing to tend'])
      end

      it 'cures for anyone where that is chosen, and does nothing where that is' do
        suite.settings['doll-click'] = 'cure'
        m = me.merge(profession: 'Warrior', bleed: rows)
        expect(suite.doll_act('back', m)).to eq(['cure back', 'cure back - bleeding 1 a round'])
        expect(suite.doll_act('rightArm', m)).to eq(['cure right arm', 'cure right arm - bandaged'])
        expect(suite.doll_act('head', m)).to eq(['cure head', 'cure head'])
        suite.settings['doll-click'] = 'off'
        expect(suite.doll_act('back', m)).to eq([nil, 'back - bleeding 1 a round'])
        expect(suite.doll_act('head', m)).to eq([nil, 'head'])
        suite.settings['doll-click'] = 'sideways' # a value LODE never wrote: as the usual one
        expect(suite.doll_act('head', m.merge(bleed: nil))).to eq(['tend my head', 'tend head'])
      end

      it 'sends what the tip said, and nothing where there is nothing to do' do
        sent = []
        allow(suite).to receive(:put) { |line| sent << line }
        suite.settings['doll-click'] = 'auto'
        allow(suite).to receive(:model).and_return(me.merge(profession: 'Rogue', bleed: rows))
        %w[back rightArm head nsys].each { |area| suite.handle_region(area) }
        expect(sent).to eq(['tend my back'])
        allow(suite).to receive(:model).and_return(me.merge(profession: 'Empath', bleed: rows))
        %w[back nsys].each { |area| suite.handle_region(area) }
        expect(sent).to eq(['tend my back', 'cure back', 'cure nerves'])
        allow(suite).to receive(:model).and_return(nil)
        suite.handle_region('head')
        expect(sent.last).to eq('tend my head')
      end
    end

    describe 'on the doll' do
      let(:me) { spec.busy_model(wounds: { 'back' => [2, 0], 'rightArm' => [2, 0], 'abdomen' => [3, 0], 'head' => [1, 0] }, profession: 'Warrior') }

      def reds(layers) = layers.select { |ly| ly[:kind] == :rectangle && ly[:color] == suite::BLEED_RED }
      def doll(m) = suite.l6_part_layers('doll', m, src, 94, 182)

      it 'marks a wound that bleeds with a drop and one that is bandaged with a cross, beside its badge' do
        plain = doll(me)
        expect(reds(plain)).to be_empty
        expect(doll(me.merge(bleed: {})).reject { |ly| ly[:kind] == :region }).to eq(plain.reject { |ly| ly[:kind] == :region }) # known, and nothing bleeds
        one = doll(me.merge(bleed: rows.slice('back')))
        two = doll(me.merge(bleed: rows.slice('rightArm')))
        expect(reds(one).size).to eq(3) # the point of the drop
        expect(reds(two).size).to eq(2) # the two bars of the cross
        expect(reds(two).map { |ly| [ly[:w], ly[:h]] }).to contain_exactly([suite::BLEED_MARK_PX - 4, 2], [2, suite::BLEED_MARK_PX - 4])
        added = one - plain
        badge = suite::BODY['back']
        expect(added.reject { |ly| ly[:kind] == :region }.map { |ly| ly[:x] }.min).to be >= badge[1] + (suite::BADGE_PX / 2) # at the right of the badge
        expect(added.reject { |ly| ly[:kind] == :region }.map { |ly| ly[:y] }).to all(be_between(badge[2] + suite::L6_DOLL_DY - 8, badge[2] + suite::L6_DOLL_DY + 10))
        all = doll(me.merge(bleed: rows))
        expect(reds(all).size).to eq(3 + 2 + 3)
        expect((all - plain).reject { |ly| ly[:kind] == :region }).to all(satisfy { |ly| ly[:x] >= 0 && ly[:x] + ly[:w] <= 94 && ly[:y] >= 0 && ly[:y] + ly[:h] <= 182 }) # inside the part
        expect(reds(doll(me.merge(bleed: { 'tail' => rows['back'] })))).to be_empty # an area the doll has no place for
      end

      it 'says in each area\'s tip what a click does, and takes a click only where it does something' do
        at = ->(m, area) { doll(m).find { |ly| ly[:kind] == :region && ly[:key] == area }.values_at(:label, :activates) }
        suite.settings['doll-click'] = 'auto'
        expect(at.(me, 'head')).to eq(['tend head', true])
        m = me.merge(bleed: rows)
        expect(at.(m, 'back')).to eq(['tend back - bleeding 1 a round, takes 3s', true])
        expect(at.(m, 'rightArm')).to eq(['right arm - bandaged', false])
        expect(at.(m, 'head')).to eq(['head - not bleeding, so there is nothing to tend', false])
        expect(at.(m.merge(profession: 'Empath'), 'rightArm')).to eq(['cure right arm - bandaged', true])
        expect(doll(m).count { |ly| ly[:kind] == :region }).to eq(doll(me).count { |ly| ly[:kind] == :region }) # every area is still there to read
      end

      it 'is the same on the doll of BATTLE, at the size that one has' do
        suite.settings.merge!('battle-doll' => 'left', 'doll-click' => 'auto')
        allow(suite::BattleArt).to receive_messages(all: {}, left_owed: [0, 0])
        stage = lambda do |m, size|
          look = { list: [], hits: {}, names: true, health: 'numbers', doll: { side: 'left', size: size, debuffs: false, buffs: false, hurt: true, bars: false } }
          suite.l6_part_layers('battle', m.merge(battle: look), src, 700, 420)
        end
        plain = stage.(me, 100)
        marked = stage.(me.merge(bleed: rows), 100)
        expect(reds(plain)).to be_empty
        expect(reds(marked).size).to eq(8)
        expect(marked.find { |ly| ly[:key] == 'back' }).to include(label: 'tend back - bleeding 1 a round, takes 3s', activates: true)
        expect(marked.find { |ly| ly[:key] == 'rightArm' }).to include(label: 'right arm - bandaged', activates: false)
        large = stage.(me.merge(bleed: rows), 200)
        expect(reds(large).map { |ly| ly[:w] }.max).to be > reds(marked).map { |ly| ly[:w] }.max # it grows with the doll
      end

      it 'is read out on the simple page, with a button only where a click does something' do
        suite.settings['doll-click'] = 'auto'
        items = suite.simple_doll(me.merge(bleed: rows))
        expect(items).to include([:button, 'back: wound 2, bleeding 1 a round. Tend', 'back: wound 2, bleeding 1 a round. Tend back', 'back', [:region, 'back']],
                                 [:text, 'right arm: wound 2, bandaged'], [:text, 'abdomen: wound 3, bleeding 12 a round'], [:text, 'head: wound 1'])
        expect(suite.simple_doll(me)).to include([:button, 'head: wound 1. Tend', 'head: wound 1. Tend head', 'head', [:region, 'head']])
        expect(suite.simple_doll(me.merge(profession: 'Empath', bleed: rows))).to include([:button, 'right arm: wound 2, bandaged. Cure', 'right arm: wound 2, bandaged. Cure right arm', 'rightArm', [:region, 'rightArm']])
      end
    end

    describe 'as settings' do
      it 'is a switch and a choice in the doll\'s menu, and the same two in the menu of BATTLE\'s doll' do
        suite.settings.merge!('doll-bleed' => true, 'doll-click' => 'auto', 'battle-doll' => 'right')
        press = lambda do |part, key|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          part == 'doll' ? suite.style_menus(tb, events, ['doll'], {}) : suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state({ rects: { 'battle' => [0, 0, 600, 200] } }, { list: [] }))
          btn = tb.build.each.find { |c| c.props[:key] == key }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [btn.props[:indicator].to_s, btn.props[:checked], btn.props[:label], events.pop(true)]
        end
        allow(suite::BattleArt).to receive_messages(all: {}, left_owed: [0, 0])
        expect(press.('doll', 'doll_bleed')).to eq(['check', true, 'Mark the wounds that bleed or are bandaged', [:dialog, :doll_set, 'doll-bleed', false]])
        expect(press.('doll', 'doll_click_auto')).to eq(['radio', true, 'Cure it as an Empath, tend it as anyone else', [:dialog, :doll_set, 'doll-click', 'auto']])
        expect(press.('doll', 'doll_click_tend')).to eq(['radio', false, 'Tend it (TEND, first aid)', [:dialog, :doll_set, 'doll-click', 'tend']])
        expect(press.('doll', 'doll_click_cure')[3]).to eq([:dialog, :doll_set, 'doll-click', 'cure'])
        expect(press.('doll', 'doll_click_off')[3]).to eq([:dialog, :doll_set, 'doll-click', 'off'])
        expect(press.('battle', 'doll-bleed')).to eq(['check', true, 'The wounds that bleed or are bandaged, marked (on DOLL too)', [:dialog, :doll_set, 'doll-bleed', false]])
        expect(press.('battle', 'battle-doll-click-tend')).to eq(['radio', false, 'Tend it (TEND, first aid)', [:dialog, :doll_set, 'doll-click', 'tend']])
        suite.dialog_handle([:dialog, :doll_set, 'doll-click', 'tend'])
        suite.dialog_handle([:dialog, :doll_set, 'doll-bleed', false])
        expect(suite.settings.values_at('doll-bleed', 'doll-click')).to eq([false, 'tend'])
        expect(press.('doll', 'doll_bleed')[1]).to be(false)
        expect(press.('doll', 'doll_click_tend')[1]).to be(true)
        expect(press.('battle', 'battle-doll-click-tend')[1]).to be(true)
        suite.dialog_handle([:dialog, :doll_set, 'doll-click', 'amputate'])
        suite.dialog_handle([:dialog, :doll_set, 'doll-bleed', 'maybe'])
        suite.dialog_handle([:dialog, :doll_set, 'design', 'l1'])
        expect(suite.settings.values_at('doll-bleed', 'doll-click')).to eq([false, 'tend'])
        expect(suite.settings['design']).not_to eq('l1')
      end

      it 'is in SETTINGS on the page of the doll, and goes back with the part' do
        fields = suite.dialog_settings_fields.to_h { |f| [f[:key], f] }
        expect(fields['doll-click'][:options].map { |o| o[:value] }).to eq(%w[auto cure tend off])
        expect(fields).to have_key('doll-bleed')
        pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], [*sec[:fields]].map { |f| f[:key] }] }
        expect(pages['Doll']).to include('doll-bleed', 'doll-click')
        suite.settings.merge!('doll-bleed' => false, 'doll-click' => 'off')
        allow(suite).to receive(:msg)
        suite.part_reset('doll')
        expect(suite.settings.values_at('doll-bleed', 'doll-click')).to eq([true, 'auto'])
        expect('doll_click_menu').to match(suite::SIMPLE_MENU_SKIP)
      end
    end
  end

  describe 'the BATTLE part' do
    let(:src) { spec.art.merge(prefix: '/data/', pics: '/pics/', dot: '/data/dot.png') }
    let(:arts) { { 'niveous_giant_warg' => ['niveous_giant_warg.png', 360, 300], 'gigas_shield_maiden' => ['gigas_shield-maiden.png', 200, 360] } }
    let(:shown) { { rects: { 'battle' => [0, 0, 600, 200] } } }

    before do
      allow(suite::BattleArt).to receive(:all).and_return(arts)
      allow(suite::BattleArt).to receive(:left_owed).and_return([0, 0]) # (the pictures facing left are made, unless an example says otherwise)
      %i[@battle_kinds @battle_hits @battle_places @battle_room @battle_test @battle_test_hits @battle_due @battle_heard].each { |v| suite.instance_variable_set(v, nil) }
    end

    # Without your doll, unless an example asks for it: most of these are about the creatures.
    around do |example|
      was = suite.settings['battle-doll']
      suite.settings['battle-doll'] = 'off'
      example.run
    ensure
      suite.settings['battle-doll'] = was
    end

    after { %i[@battle_test @battle_hits @battle_heard].each { |v| suite.instance_variable_set(v, nil) } }

    def foe(id, more = {})
      { id: id, name: 'niveous giant warg', full: 'niveous giant warg', noun: 'warg', art: 'niveous_giant_warg', grow: 1.0, statuses: [], badges: [], badge_lich: [], hp: [450, 600], target: false, dead: false }.merge(more)
    end

    def drawn(list, w: 600, h: 200, **more) = suite.l6_part_layers('battle', { battle: { list: list, hits: {}, names: true, health: 'numbers' }.merge(more) }, src, w, h)
    def pictures(layers) = layers.select { |ly| ly[:kind] == :image && ly[:src].include?('/creatures/') && !ly[:tint] }
    def words(layers) = layers.filter_map { |ly| ly[:text] }

    describe 'a boss' do
      let(:arts) { super().merge('battle_worn_empyrean_captain' => ['battle-worn_empyrean_captain.png', 340, 360]) }
      let(:fixed) { { fixed: { size: 96, space: 100, rows: 1, fit: false } } }

      def captain(more = {}) = suite.battle_boss(foe('9', { name: 'captain', full: 'battle-worn Empyrean captain', art: 'battle_worn_empyrean_captain', grow: 0.8, hp: [5456, 10_000] }.merge(more)))
      def one(layers, name) = pictures(layers).select { |ly| ly[:src].include?(name) }
      def place(layers, id) = layers.find { |ly| ly[:kind] == :region && ly[:key] == "tgt_#{id}" }.values_at(:x1, :x2)

      it 'is one by its health or its kind, never by a follower that was raised or a phylactery' do
        boss = ->(more) { suite.battle_boss(foe('1', more))[:boss] == true }
        expect(boss.({ hp: [1, 3000] })).to be(true)
        expect(boss.({ hp: nil, art: 'silver_scaled_cold_wyrm' })).to be(true)
        expect(boss.({ hp: nil, full: 'snowy warg packmother', art: 'warg_packmother' })).to be(true)
        expect([{ hp: [2700, 2700] }, { hp: nil }, { full: 'animated snowy warg packmother', art: 'warg_packmother', hp: [7500, 7500] }, { relic: true, hp: [9000, 9000] }].map(&boss)).to eq([false] * 4)
      end

      it 'fills the part in the fixed formation as it does in the other, alone' do
        fix, free = [fixed, {}].map { |look| one(drawn([captain], w: 900, h: 780, **look), 'captain')[0] }
        expect(fix).to eq(free)
        expect(fix[:h]).to be > 650
        expect(one(drawn([captain], w: 500, h: 780, **fixed), 'captain')[0][:w]).to be > 480 # all of a narrow part
      end

      it 'takes the width the others leave, who keep their size and their places at the end you are at' do
        %w[right left].each do |face|
          list = (1..2).map { |i| foe(i.to_s, slot: i - 1) }
          before = drawn(list, w: 900, h: 780, face: face, **fixed)
          with = drawn([captain, *list], w: 900, h: 780, face: face, **fixed)
          expect(one(with, 'warg').map { |ly| ly.slice(:x, :y, :w, :h) }).to eq(one(before, 'warg').map { |ly| ly.slice(:x, :y, :w, :h) })
          expect(one(with, 'captain')[0][:h]).to be > 550
          (bx1, bx2), *others = %w[9 1 2].map { |id| place(with, id) }
          expect(others.all? { |x1, x2| x2 <= bx1 || x1 >= bx2 }).to be(true)
          expect(others.all? { |x1, _| face == 'left' ? x1 < bx1 : x1 > bx1 }).to be(true)
        end
      end

      it 'has the others smaller before any of them is left out, and no smaller than can be read' do
        big = { fixed: fixed[:fixed].merge(size: 200, rows: 2) }
        sizes = [1, 6, 60].to_h do |count|
          layers = drawn([captain, *(1..count).map { |i| foe(i.to_s, slot: i - 1) }], w: 900, h: 780, **big)
          [count, [one(layers, 'warg').size, one(layers, 'warg').map { |ly| ly[:w] }.max, words(layers).grep(/more/).size]]
        end
        expect(sizes[1]).to eq([1, 196, 0])
        expect(sizes[6][0]).to eq(6)
        expect(sizes[6][1]).to be < 196
        expect(sizes[60][1]).to be >= suite::BATTLE_FIXED_LEAST - 8
        expect(sizes[60][2]).to eq(1)
      end

      it 'has none of the others over the edge of a narrow part, however large and far apart they are set' do
        %w[right left].each do |face|
          layers = drawn([captain, foe('1', slot: 0)], w: 340, h: 600, face: face, hazards: ['fire cloud'], fixed: { size: 240, space: 150, rows: 1, fit: false })
          expect(one(layers, 'warg').size).to eq(1)
          expect(one(layers, 'warg')[0]).to satisfy { |ly| ly[:x] >= 0 && ly[:x] + ly[:w] <= 340 }
          expect(place(layers, '1')).to all(be_between(0, 340))
        end
      end

      it 'is far larger than the others in the formation that fills the part too, with the hazards at your end' do
        layers = drawn([captain, foe('1'), foe('2')], w: 900, h: 780, hazards: ['fire cloud'])
        expect(one(layers, 'captain')[0][:h]).to be > 550
        expect(one(layers, 'warg').size).to eq(2)
        expect(one(layers, 'warg').map { |ly| ly[:h] }.max).to be < 200
        expect(layers.select { |ly| ly[:text].to_s.match?(/Fire/) }.map { |ly| ly[:x] }.min).to be > place(layers, '9')[1]
      end

      it 'takes no place of the formation, and none of the layers the others need however hard it is hit' do
        slots = suite.battle_slots([captain, foe('1'), foe('2')])
        expect(slots.map { |cr| cr[:slot] }).to eq([nil, 0, 1])
        now = suite.battle_now
        hits = { '9' => (1..40).map { |i| { id: '9', n: i, amount: 100 + i, at: now } } }
        layers = drawn([captain, *(1..6).map { |i| foe(i.to_s, slot: i - 1) }], w: 1400, h: 400, hits: hits, **fixed, fixed: fixed[:fixed].merge(size: 48))
        expect(one(layers, 'warg').size).to eq(6)
        expect(layers.size).to be <= suite::LAYER_LIMIT
        many = (1..50).map { |i| foe(i.to_s, slot: i - 1) }
        calm, hard = [{}, hits].map { |some| drawn([captain, *many], w: 1400, h: 700, hits: some, fixed: { size: 48, space: 100, rows: 4, fit: false }) }
        expect(one(hard, 'warg').size).to eq(one(calm, 'warg').size)
        expect(hard.size).to be <= suite::LAYER_LIMIT
      end

      it 'remembers where each was drawn in all of the field, for what a search gives' do
        list = [captain, foe('1', slot: 0), foe('2', slot: 1)]
        layers = nil
        3.times { layers = drawn(list, w: 900, h: 780, **fixed) }
        spots = suite.instance_variable_get(:@battle_spots)
        expect(%w[9 1 2].map { |id| spots[id][0] }).to eq(%w[9 1 2].map { |id| place(layers, id)[0] })
      end

      it 'is marked in what the part is given, before its health is known too' do
        allow(suite).to receive_messages(part_read?: true, creature_record: nil)
        given = { id: '9', name: 'captain', full: 'battle-worn Empyrean captain', noun: 'captain', statuses: [], badges: [], badge_lich: [], hp: nil, dead: false }
        expect(suite.battle_state(shown, { list: [given] })[:list][0]).to include(boss: true, grow: 1.0)
      end
    end

    it 'starts hidden, is worked out only while it shows, and has its own page in SETTINGS' do
      expect(suite.l6_default_on?('battle')).to be(false)
      expect(suite.battle_state({ rects: {} }, { list: [foe('1')] })).to be_nil
      expect(suite.part_settings('battle')).to eq('Battle')
    end

    describe 'with CREATURES down to its counts and bounty' do
      let(:crs) { spec.busy_model[:suite][:creatures].merge(lines: [['Report to Guard', :gold, nil]], action: ['Go2 Guard', 'Go there', [:go, 'guard']], brief: true) }

      def model(more = {}) = { suite: { creatures: crs }, battle: { list: [] } }.merge(more)
      def rows(layers) = layers.select { |ly| ly[:key].to_s.start_with?('tgt_', 'loot_') }

      it 'keeps the heading, the counts and the bounty, and leaves the list to BATTLE' do
        part = suite.l6_part_layers('creatures', model, src, 400, 300)
        expect(rows(part)).to eq([])
        expect(words(part)).to include('Report to Guard', 'Go2 Guard')
        expect(words(part)).not_to include('No creatures')
        expect(part.count { |ly| ly[:key].to_s.start_with?('tip_count_') }).to be > 1
        expect(suite.list_max['creatures']).to eq(0) # nothing to scroll
      end

      it 'has its list back when BATTLE is hidden or the choice is off, and always on the simple page' do
        expect(rows(suite.l6_part_layers('creatures', model(battle: nil), src, 400, 300))).not_to be_empty
        off = model(suite: { creatures: crs.merge(brief: false) })
        expect(rows(suite.l6_part_layers('creatures', off, src, 400, 300))).not_to be_empty
        expect(suite.simple_read('creatures', model, src).count { |kind,| kind == :button })
          .to eq(suite.simple_read('creatures', model(battle: nil), src).count { |kind,| kind == :button })
      end

      it 'puts the bounty button beside its words where the part is too low for it under them' do
        quiet = model(suite: { creatures: crs.merge(counts: [], lines: [['Report to Guild', :gold, nil]], action: ['Complete Bounty', 'Runs it', true]) })
        find = lambda do |part|
          [part.find { |ly| ly[:key] == 'cw_action' }, part.find { |ly| ly[:kind] == :label && ly[:text] == 'Report to Guild' }]
        end
        chip, said = find.(suite.l6_part_layers('creatures', quiet, src, 270, 300))
        expect(chip[:y1]).to be >= said[:y] + said[:h] - 2 # with the room, under them as ever
        low = suite.title_px + suite.row_px + 6
        chip, said = find.(suite.l6_part_layers('creatures', quiet, src, 270, low))
        expect(chip[:y2]).to be <= low
        expect(chip[:x1]).to be >= said[:x] + suite.text_w('Report to Guild', suite::BODY_SIZE)
        expect(chip[:x2]).to be <= 270
        expect(said[:x] + said[:w]).to be <= chip[:x1] # the words stop short of it
        expect((chip[:y1] + chip[:y2]) / 2.0).to be_within(4).of(said[:y] + (said[:h] / 2.0)) # on their line
        # Too narrow for both on a line, it stays under them.
        chip, said = find.(suite.l6_part_layers('creatures', quiet, src, 150, low))
        expect(chip[:x1]).to eq(4) if chip && said
      end

      it 'keeps the bounty button inside a low part, however large the text' do
        [1.0, 1.5, 2.0, 3.0].each do |scale|
          suite.with_font(scale) do
            h = suite.with_font(1.0) { suite.creatures_top(0) } + 4
            font = suite.l6_part_font('creatures', 400, h, model)
            part = suite.with_font(font) { suite.l6_part_layers('creatures', model, src, 400, h) }
            chip = part.find { |ly| ly[:key] == 'cw_action' }
            expect(chip[:y2]).to be <= h, scale.to_s
          end
        end
        low = suite.with_font(2.0) { suite.creatures_top(0) } + 8 # just enough for the heading, far too low for a list
        with, without = suite.with_font(2.0) { [model, model(battle: nil)].map { |m| suite.l6_part_font('creatures', 600, low, m) } }
        expect(with).to eq(2.0)
        expect(without).to be < 2.0
      end

      def spots(layers) = layers.select { |ly| ly[:key].to_s.start_with?('tip_count_') }

      it 'has each count on a line of its own, then the bounty and its button, so it can be narrow' do
        [90, 130, 400].each do |w|
          part = suite.l6_part_layers('creatures', model, src, w, 200)
          at = spots(part)
          expect(at.map { |r| r[:x1] }.uniq).to eq([4])
          expect(at.map { |r| r[:y1] }).to eq(at.map { |r| r[:y1] }.sort.uniq)
          bounty = part.find { |ly| ly[:text].to_s.start_with?('Report') }
          button = part.find { |ly| ly[:key] == 'cw_action' }
          expect([at.last[:y2], bounty[:y]].max).to eq(bounty[:y])
          expect(button[:y1]).to be > bounty[:y]
          expect(part.select { |ly| ly[:kind] == :region }.map { |r| r[:x2] }.max).to be <= w
          expect(words(part).grep(/crit/)).to be_empty # an icon says it better
          expect(part.reject { |ly| ly[:kind] == :region }.map { |ly| ly[:x] + ly[:w] }.max).to be <= w if w >= 130 # (the title alone is 60 wide)
        end
        expect(words(suite.l6_part_layers('creatures', model, src, 130, 200))).to include('3 creatures', '0 hazards', '1 dead')
        expect(words(suite.l6_part_layers('creatures', model, src, 60, 200))).to include('3', '0', '1') # beside their icons
        allow(suite).to receive_messages(text_mode?: true, text_window?: true)
        expect(words(suite.l6_part_layers('creatures', model, src, 70, 200))).to include('3 crit', '0 haz', '1 dead')
      end

      it 'never loses a count: more to a line, the usual heading, or smaller icons where it is low' do
        [20, 40, 72].each do |px|
          allow(suite).to receive(:list_px).and_return(px)
          [[60, 60], [90, 72], [100, 110], [150, 60], [300, 50], [600, 40]].each do |w, h|
            [1.0, 2.0].each do |scale|
              suite.with_font(scale) do
                font = suite.l6_part_font('creatures', w, h, model)
                part = suite.with_font(font) { suite.l6_part_layers('creatures', model, src, w, h) }
                expect(spots(part).size).to eq(3), "#{px} #{w}x#{h} #{scale}"
                said = spots(part).map { |r| part.find { |ly| ly[:kind] == :label && ly[:x].between?(r[:x1], r[:x2]) && ly[:y].between?(r[:y1] - 1, r[:y2]) && ly[:text] =~ /\A\d/ } }
                expect(said.compact.size).to eq(3), "#{px} #{w}x#{h} #{scale}"
                expect(part.reject { |ly| ly[:kind] == :region }).to all(satisfy { |ly| ly[:x] >= 0 && ly[:y] >= 0 && ly[:w].positive? && ly[:h].positive? })
              end
            end
          end
        end
        allow(suite).to receive(:list_px).and_return(60)
        part = suite.l6_part_layers('creatures', model, src, 100, 110)
        expect(spots(part).map { |r| r[:y2] }.max).to be < part.find { |ly| ly[:key] == 'cw_action' }[:y1]
        expect(part.find { |ly| ly[:key] == 'cw_action' }[:y2]).to be <= 110
        allow(suite).to receive(:list_px).and_return(24)
        expect(spots(suite.l6_part_layers('creatures', model, src, 400, 72)).map { |r| r[:y1] }.uniq.size).to eq(1) # low and wide: side by side
      end
      it 'is chosen from the right-click menu and saved' do
        allow(suite).to receive(:save_settings)
        stub_const('Lode::GameObj', double(npcs: [], targets: [], loot: []))
        stub_const('Lode::XMLData', double(current_target_id: '0'))
        allow(suite).to receive_messages(creature_window: nil, bounty_lines: [[], nil])
        was = suite.settings['creature-brief']
        suite.dialog_handle([:dialog, :creature_brief, true])
        expect(suite.settings['creature-brief']).to be(true)
        expect(suite.creatures_state[:brief]).to be(true)
        suite.dialog_handle([:dialog, :creature_brief, false])
        expect(suite.creatures_state[:brief]).to be(false)
      ensure
        suite.settings['creature-brief'] = was
      end
    end

    describe 'the counts and the bounty of CREATURES, each on or off' do
      around do |example|
        was = suite::CREATURE_SHOWS.values.to_h { |k| [k, suite.settings[k]] }
        example.run
      ensure
        suite.settings.merge!(was)
      end

      before do
        allow(suite).to receive(:save_settings)
        stub_const('Lode::GameObj', double(npcs: [], targets: [], loot: []))
        stub_const('Lode::XMLData', double(current_target_id: '0'))
        allow(suite).to receive_messages(creature_window: nil, bounty_lines: [[['Kill 3', nil]], ['Go2 Guard', 'Go there', true]])
      end

      it 'has a switch for each, with BATTLE or without' do
        seen = -> { suite.creatures_state.then { |c| c[:counts].map(&:first) + (c[:lines] + [c[:action]].compact).map(&:first) } }
        all = ['claw.creature', 'hazard.hazard', 'skull.dead', 'Kill 3', 'Go2 Guard']
        expect(seen.call).to eq(all)
        { 'claw.creature' => %w[claw.creature], 'hazard.hazard' => %w[hazard.hazard], 'skull.dead' => %w[skull.dead], 'bounty' => ['Kill 3', 'Go2 Guard'] }.each do |what, gone|
          suite.dialog_handle([:dialog, :creature_show, what, false])
          expect(seen.call).to eq(all - gone), what
          expect(suite.part_resets).to include('creatures')
          suite.dialog_handle([:dialog, :creature_show, what, true])
          expect(seen.call).to eq(all), what
        end
        suite.dialog_handle([:dialog, :creature_show, 'font-scale', false]) # nothing else is set by it
        expect(suite.settings['font-scale']).not_to be(false)
        expect(suite.settings.key?(nil)).to be(false)
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*suite::CREATURE_SHOWS.values)
      end

      it 'gives the bounty\'s room to the list' do
        c = spec.busy_model[:suite][:creatures]
        first = lambda do |shows, lines, brief: false|
          m = { suite: { creatures: c.merge(shows: shows, lines: lines, action: nil, target_row: false, brief: brief) } }
          layers = suite.l6_part_layers('creatures', m, src, 300, 200)
          [layers.select { |ly| ly[:key].to_s.match?(/\A(?:tgt|loot)_/) }.map { |ly| ly[:y1] }.min, layers.count { |ly| ly[:key].to_s.match?(/\A(?:tgt|loot)_/) }]
        end
        with = first.({ 'bounty' => true }, [['Kill 3', nil]])
        without = first.({ 'bounty' => false }, [])
        expect(with[0] - without[0]).to be >= 2 * suite.row_px
        expect(without[1]).to be >= with[1]
        expect(without[0]).to be >= suite.cr_head_h
      end
    end

    describe 'your vitals, each in the model only while a bar shows it' do
      let(:every) { suite::VITAL_MODEL.keys }
      let(:bars) { { rects: { 'bars' => [0, 0, 300, 60] } } }
      let(:both) { { rects: { 'bars' => [0, 0, 300, 60], 'battle' => [0, 60, 600, 200] } } }
      let(:neither) { { rects: { 'map' => [0, 0, 300, 300] } } }
      let(:now) { { health: 212, mana: 80, stamina: 90, spirit: 9, stance: 80, burden: 10, mind: 40, fxp: 500 } }

      around do |example|
        keys = [*suite::BAR_SHOWS.values.map(&:first), *suite::BATTLE_BAR_SHOWS.values.map(&:first), 'battle-bars', 'display-fxp', 'simple-page']
        was = keys.to_h { |k| [k, suite.settings[k]] }
        arranging = suite.instance_variable_get(:@l6_arrange)
        keys.each { |k| suite.settings[k] = true }
        suite.settings.merge!('battle-bars' => false, 'simple-page' => false, 'display-fxp' => false)
        suite.instance_variable_set(:@l6_arrange, false)
        example.run
      ensure
        suite.settings.merge!(was)
        suite.instance_variable_set(:@l6_arrange, arranging)
      end

      before do
        at = now
        stub_const('Char', Module.new.tap do |c|
          { health: :health, mana: :mana, stamina: :stamina, spirit: :spirit }.each do |name, key|
            c.define_singleton_method(name) { at[key] }
            c.define_singleton_method(:"max_#{name}") { 300 }
          end
        end)
        stub_const('XMLData', Module.new.tap do |x|
          x.define_singleton_method(:stance_value) { at[:stance] }
          x.define_singleton_method(:stance_text) { 'guarded' }
          x.define_singleton_method(:encumbrance_value) { at[:burden] }
          x.define_singleton_method(:encumbrance_text) { 'None' }
          x.define_singleton_method(:mind_value) { at[:mind] }
          x.define_singleton_method(:mind_text) { 'clear' }
        end)
        stub_const('Experience', Module.new.tap do |e|
          e.define_singleton_method(:fxp_current) { at[:fxp] }
          e.define_singleton_method(:fxp_max) { 1000 }
        end)
      end

      it 'counts a bar as seen while the BARS part or BATTLE shows it, and as idle when neither does' do
        expect(suite.vitals_idle(neither)).to eq(every) # no part that draws a bar
        expect(suite.vitals_idle(bars)).to eq([])
        suite.settings['bar-mana'] = false
        expect(suite.vitals_idle(bars)).to eq([:mana])
        expect(suite.vitals_idle(shown)).to eq(every) # BATTLE without its bars
        suite.settings['battle-bars'] = true
        expect(suite.vitals_idle(shown)).to eq([]) # off in BARS, which is not there: BATTLE has it
        suite.settings.merge!('battle-bar-health' => false, 'battle-bar-mind' => false)
        expect(suite.vitals_idle(shown)).to eq(%i[health mind])
        expect(suite.vitals_idle(both)).to eq([]) # each is on in one of the two
        suite.settings['battle-bar-mana'] = false
        expect(suite.vitals_idle(both)).to eq([:mana])
        suite.settings['bar-mind'] = false
        expect(suite.vitals_idle(both)).to eq(%i[mana mind])
        panel = { rects: { 'cp_1' => [0, 0, 300, 200] }, panels: { 'cp_1' => { parts: %w[bars] } } }
        expect(suite.vitals_idle(panel)).to eq(%i[mana mind]) # BARS in a panel of your own
        suite.settings['bar-stamina'] = false
        expect(suite.vitals_idle(bars)).to eq(%i[mana stamina mind]) # on among BATTLE's bars, but BATTLE is not there
        suite.settings['bar-stamina'] = true
        # The simple page reads them out on terms of its own, and a layout being arranged is left alone.
        suite.settings['simple-page'] = true
        expect(suite.vitals_idle(neither)).to eq([])
        suite.settings['simple-page'] = false
        suite.instance_variable_set(:@l6_arrange, true)
        expect(suite.vitals_idle(neither)).to eq([])
      end

      it 'leaves an idle one out of the model, so its changes draw nothing again, and keeps every other as it was' do
        expect(suite.vitals_state(bars)).to eq(health: [212, 300], mana: [80, 300], stamina: [90, 300], spirit: [9, 300], stance_value: 80, stance_text: 'guarded',
                                               enc_value: 10, enc_text: 'None', mind_value: 40, mind_text: 'clear', fxp: [500, 1000])
        suite.settings['display-fxp'] = true
        expect(suite.vitals_state(bars)[:mind_text]).to eq('clear (500/1000)')
        suite.settings.merge!('bar-mana' => false, 'bar-stance' => false, 'bar-mind' => false, 'bar-burden' => false)
        was = suite.vitals_state(bars)
        expect(was).to include(mana: nil, stance_value: nil, stance_text: nil, mind_value: nil, mind_text: nil, fxp: nil, enc_value: nil, enc_text: nil, health: [212, 300], spirit: [9, 300])
        expect(was.keys).to match_array(suite::VITAL_MODEL.values.flatten)
        now.merge!(mana: 79, stance: 60, mind: 55, fxp: 620, burden: 30) # a mana tick, a stance change, experience, a heavier pack
        expect(suite.vitals_state(bars)).to eq(was) # the model is the same: the page is not drawn again
        now[:health] = 180
        expect(suite.vitals_state(bars)).not_to eq(was)
        expect(suite.vitals_state(neither).values).to all(be_nil)
        # BATTLE's own bars count: mana there brings it back.
        suite.settings['battle-bars'] = true
        expect(suite.vitals_state(both)).to include(mana: [79, 300], stance_value: 60, mind_value: 55)
        expect(spec::CODE).to include('**vitals_state(l6),') # (the model is built from it)
      end

      it 'draws the bars that are on when the ones that are off are not in the model' do
        suite.settings.merge!('bar-mana' => false, 'bar-stance' => false, 'bar-mind' => false)
        m = spec.busy_model.merge(suite.vitals_state(bars)).merge(bars_off: suite.bars_off, l6: bars)
        rows = suite.vital_bar_rows(m)[0]
        expect(rows.map { |r| r[1] }).to eq(%i[health stamina spirit burden])
        expect(rows.map { |r| r[4] }).to eq(['212/300', '90/300', '9/300', 'None'])
        expect { suite.l6_part_layers('bars', m, src, 306, 66) }.not_to raise_error
        expect { suite.l6_part_layers('battle', m.merge(battle: { list: [], hits: {}, names: true, health: 'numbers', bars: 100, bars_off: %i[health] }), src, 600, 200) }.not_to raise_error
      end
    end

    describe 'with your own bars along the bottom' do
      let(:mine) { spec.busy_model.slice(:health, :mana, :stamina, :spirit, :stance_value, :stance_text, :enc_value, :enc_text, :mind_value, :mind_text).merge(resources: [20_000, 90_000], resource_type: 'Vitality') }

      def barred(size, w: 992, h: 175, list: [foe('1')], **more)
        suite.l6_part_layers('battle', mine.merge(battle: { list: list, hits: {}, names: true, health: 'numbers', bars: size }.merge(more)), src, w, h)
      end

      def bars(layers) = layers.select { |ly| ly[:key].to_s.start_with?('mine_') }
      def wide(layers) = bars(layers).first.then { |r| r[:x2] - r[:x1] }

      it 'has the seven of them, on one row when there is room, under everything else' do
        l = barred(100)
        expect(bars(l).map { |r| r[:label][/\A\w+/] }).to eq(%w[Health Mana Stamina Spirit Stance Encumbrance Mind])
        expect(bars(l).map { |r| r[:y1] }.uniq.size).to eq(1)
        expect(bars(l).map { |r| r[:y2] }.max).to be <= 175
        low = l.find { |ly| ly[:text].to_s.end_with?('giant warg') }
        expect(low[:y] + low[:h]).to be <= bars(l).first[:y1]
        expect(bars(barred(100, w: 500)).map { |r| r[:y1] }.uniq.size).to eq(2)
        expect(bars(barred(nil))).to be_empty
      end

      it 'changes only their own size, and leaves the creatures room' do
        sizes = [75, 100, 150, 300].map { |s| barred(s, h: 500) }
        expect(sizes.map { |l| wide(l) }).to eq(sizes.map { |l| wide(l) }.sort.uniq)
        name = sizes.map { |l| l.find { |ly| ly[:text].to_s.end_with?('giant warg') } }
        expect(name.map { |ly| ly.values_at(:h, :font_size) }.uniq.size).to eq(1)
        [75, 150, 300].each { |s| expect(pictures(barred(s)).first[:h]).to be >= suite::BATTLE_KEEP * 0.9 }
        expect(wide(barred(300))).to be > wide(barred(100)) # as large as there is room for
      end

      it 'keeps every layer inside, whatever the size, as TEXT too, with everything else on' do
        crowd = (1..30).map { |i| foe(i.to_s, statuses: %w[stunned prone webbed], badges: Array.new(3, 'bolt.stun'), badge_lich: Array.new(3, 'stun')) }
        pals = Array.new(20) { |i| { name: "P#{i}", status: 'stunned', badge: 'bolt.stun', lich: nil, hp: [1, 2], away: false, group: i < 3 } }
        [false, true].each do |text|
          allow(suite).to receive(:text_mode?).and_return(text)
          [[992, 175], [1900, 500], [300, 200], [160, 110], [90, 60], [30, 40]].each do |w, h|
            [75, 100, 300].each do |size|
              l = barred(size, w: w, h: h, list: crowd, group: pals, people: { group: true, room: true }, hazards: %w[web cloud])
              solid = l.select { |ly| %i[image label].include?(ly[:kind]) }
              expect(solid.flat_map { |ly| ly.values_at(:x, :y, :w, :h) }).to all(be_a(Integer))
              expect(l.reject { |ly| ly[:kind] == :region }).to all(satisfy { |ly| ly[:x] >= 0 && ly[:y] >= 0 && ly[:w].positive? && ly[:h].positive? }), "#{w}x#{h} #{size} #{l.find { |ly| ly[:kind] != :region && [ly[:x], ly[:y], ly[:w] - 1, ly[:h] - 1].min.negative? }}"
              expect(bars(l).all? { |r| r[:x1] >= 0 && r[:x2] <= w && r[:y2] <= h }).to be(true), "#{w}x#{h} #{size}"
              expect(l.size).to be <= 512
            end
          end
        end
      end

      it 'has a switch for each bar, apart from those of BARS' do
        keys = suite::BATTLE_BAR_SHOWS.values.map(&:first)
        was = keys.to_h { |k| [k, suite.settings[k]] }
        allow(suite).to receive_messages(save_settings: nil, msg: nil)
        all = %w[Health Mana Stamina Spirit Stance Encumbrance Mind]
        named = -> { bars(barred(100, bars_off: suite.battle_state(shown, {})[:bars_off])).map { |r| r[:label][/\A\w+/] } }
        expect(named.call).to eq(all)
        keys.zip(all).each do |key, name|
          suite.dialog_handle([:dialog, :battle_set, key, false])
          expect(named.call).to eq(all - [name])
          expect(suite.bars_off).to be_empty
          suite.dialog_handle([:dialog, :battle_set, key, true])
        end
        suite.dialog_handle([:dialog, :battle_set, 'bar-mana', false]) # BARS' own is not BATTLE's to set
        expect(suite.settings['bar-mana']).not_to be(false)
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*keys)
        keys.each { |key| suite.dialog_handle([:dialog, :battle_set, key, false]) }
        expect(barred(100, bars_off: suite.battle_state(shown, {})[:bars_off])).to eq(barred(nil)) # none left: no room taken
        expect(suite.part_resets).to include('battle')
        suite.part_reset('battle')
        expect(named.call).to eq(all)
      ensure
        suite.settings.merge!(was)
      end

      it 'has them in a menu of their own, which the simple page leaves out' do
        press = lambda do |look|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: look)
          tree = tb.build
          expect(tree.each.find { |c| c.props[:key] == 'battle-bars-menu' }.props[:menu].to_s).to eq('submenu')
          ['battle-bars', *suite::BATTLE_BAR_SHOWS.values.map(&:first)].to_h do |key|
            btn = tree.each.find { |c| c.props[:key] == key }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [key, [btn.props[:checked], btn.props[:disabled] == true, events.pop(true).last(2)]]
          end
        end
        on = press.({ bars: 100, bars_off: %i[mana] })
        expect(on).to include('battle-bars' => [true, false, ['battle-bars', false]], 'battle-bar-mana' => [false, false, ['battle-bar-mana', true]],
                              'battle-bar-mind' => [true, false, ['battle-bar-mind', false]])
        expect(press.({ bars_off: [] })).to include('battle-bars' => [false, false, ['battle-bars', true]], 'battle-bar-mana' => [true, true, ['battle-bar-mana', false]])
        menu = suite::SimpleMenu.new(suite::SIMPLE_MENU_SKIP)
        suite.style_menus(menu, Queue.new, ['battle'], {}, battle: { bars: 100 })
        words = menu.items.map { |it| it[0] == :head ? it[1] : it[2] }.join(' ')
        expect(words).to include('Your group along the top', 'Hide this module')
        expect(words).not_to match(/bars|Stamina|Larger/i)
      end

      it 'is switched and sized from the menu and SETTINGS, and is off until then' do
        keys = %w[battle-bars battle-bars-size battle-room]
        was = keys.to_h { |k| [k, suite.settings[k]] }
        allow(suite).to receive(:save_settings)
        expect(suite.battle_state(shown, {})).not_to include(:bars)
        suite.dialog_handle([:dialog, :battle_set, 'battle-bars', true])
        expect(suite.battle_state(shown, {})[:bars]).to eq(100)
        suite.dialog_handle([:dialog, :battle_bars_step, 1])
        expect(suite.battle_state(shown, {})[:bars]).to eq(125)
        suite.settings['battle-bars-size'] = 110
        suite.dialog_handle([:dialog, :battle_bars_step, 1])
        expect(suite.battle_bars_size).to eq(125)
        suite.settings['battle-bars-size'] = 110
        suite.dialog_handle([:dialog, :battle_bars_step, -1])
        expect(suite.battle_bars_size).to eq(100)
        9.times { suite.dialog_handle([:dialog, :battle_bars_step, -1]) }
        expect(suite.battle_bars_size).to eq(75)
        suite.settings['battle-bars-size'] = 9000
        expect(suite.battle_bars_size).to eq(300)
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*keys)
        allow(suite).to receive_messages(msg: nil, part_resets: ['battle'])
        suite.part_reset('battle')
        expect(suite.settings.values_at(*keys)).to eq([false, 100, false])
      ensure
        suite.settings.merge!(was)
      end

      it 'reads them on the simple page, but for those BARS reads there' do
        said = lambda do |shown, open, off: [], bars: 100, bars_off: []|
          m = mine.merge(l6: { rects: shown.to_h { |id| [id, [0, 0, 300, 200]] } }, simple_open: open, bars_off: off, resources: [1, 2], resource_type: 'Essence',
                         battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', bars: bars, bars_off: bars_off })
          suite.simple_read('battle', m, src).map { |it| it[1] }.drop_while { |text| text != 'You' }.map { |text| text[/\A\w+/] }
        end
        all = %w[You Health Mana Stamina Spirit Stance Encumbrance Mind]
        expect(said.(%w[battle], %w[battle bars])).to eq(all) # BARS is not on the layout
        expect(said.(%w[battle bars], %w[battle])).to eq(all) # there, and shut
        expect(said.(%w[battle bars], %w[battle bars])).to eq([])
        expect(said.(%w[battle bars], %w[battle bars], off: %i[mana mind])).to eq(%w[You Mana Mind])
        expect(said.(%w[battle], %w[battle], bars_off: %i[mana mind])).to eq(all - %w[Mana Mind])
        expect(said.(%w[battle], %w[battle], bars: nil)).to eq([])
      end
    end

    describe 'with the hazards in it' do
      def hazy(names, list: [foe('1'), foe('2')], **more) = drawn(list, hazards: names, **more)
      def clouds(layers) = layers.select { |ly| ly[:kind] == :image && ly[:src].to_s =~ /hazard/ }
      def tips(layers) = layers.select { |ly| ly[:key].to_s.start_with?('tip_haz_') }

      it 'stands them before the creatures at the end you are at, small and one over the other, the last on the floor line, by name and x2' do
        layers = hazy(['roiling gas cloud', 'roiling gas cloud', 'frigid cyclone'])
        expect(tips(layers).map { |r| r[:label] }).to eq(['Roiling gas cloud x2 (hazard)', 'Frigid cyclone (hazard)'])
        expect(tips(layers).none? { |r| r[:activates] }).to be(true)
        expect(tips(layers).map { |r| r[:x2] }.max).to be > 580 # they face right: you are at the right
        creatures = layers.select { |ly| ly[:key].to_s.start_with?('tgt_') }
        expect(creatures.map { |r| r[:x2] }.max).to be <= tips(layers).map { |r| r[:x1] }.min
        first, last = clouds(layers)
        expect(clouds(layers).size).to eq(2)
        expect(first[:x]).to eq(last[:x]) # one stack
        expect(last[:y]).to be >= first[:y] + first[:h] + suite.row_px # the second under the first one's name
        expect(last[:y] + last[:h]).to eq(pictures(layers).map { |ly| ly[:y] + ly[:h] }.max) # on the creatures' floor line
        expect(clouds(layers).map { |ly| ly[:h] }.max).to be <= suite::BATTLE_HAZARD_MOST
        expect(tips(layers).each_cons(2).all? { |a, b| a[:y2] < b[:y1] }).to be(true) # a tip each, none over another
        expect(tips(layers).map { |r| r[:key] }.uniq.size).to eq(2)
        expect(words(layers).join(' ')).to include('gas cloud x2', 'Frigid cyclone')
        left = hazy(['roiling gas cloud', 'frigid cyclone'], face: 'left') # facing left: at the left end, the creatures after them
        expect(tips(left).map { |r| r[:x1] }.min).to be < 8
        expect(left.select { |ly| ly[:key].to_s.start_with?('tgt_') }.map { |r| r[:x1] }.min).to be >= tips(left).map { |r| r[:x2] }.max
      end

      it 'starts another stack where the height holds no more, within their share of the width, and counts the rest' do
        names = ['gas cloud', 'web', 'fire cloud', 'frigid cyclone', 'black void', 'sandstorm', 'swarm', 'ice patch', 'quicksand', 'tar pit', 'lava flow']
        wide = hazy(names, w: 1400, h: 320)
        stacks = clouds(wide).map { |ly| ly[:x] }.uniq
        expect(stacks.size).to be > 1
        expect(clouds(wide).map { |ly| ly[:x] }.min).to be >= 1400 * (1 - suite::BATTLE_HAZARDS) - 4
        expect(clouds(wide).group_by { |ly| ly[:x] }.values.map(&:size).max).to be > 1 # each of them a stack
        expect(clouds(wide).first[:x]).to eq(stacks.max) # the first stack is the one nearest you
        more = wide.find { |ly| ly[:key] == 'haz_more' }
        expect(clouds(wide).size + more[:label][/\d+/].to_i).to eq(11)
        expect(more[:label]).to include('more hazards: ').and end_with('lava flow')
        expect(clouds(wide).none? { |ly| ly[:y] < more[:y2] && ly[:y] + ly[:h] > more[:y1] && ly[:x] < more[:x2] && ly[:x] + ly[:w] > more[:x1] }).to be(true) # clear of the pictures
        expect(hazy(names.first(2), w: 1400, h: 320).find { |ly| ly[:key] == 'haz_more' }).to be_nil
        counted = 0
        (150..330).step(10).each do |h| # whatever the height: the number has the room over the stack, or a place of it
          l = hazy(names, h: h)
          rest = l.find { |ly| ly[:key] == 'haz_more' } or next
          counted += 1
          expect(clouds(l).none? { |ly| ly[:y] < rest[:y2] && ly[:y] + ly[:h] > rest[:y1] && ly[:x] < rest[:x2] && ly[:x] + ly[:w] > rest[:x1] }).to be(true), "h #{h}"
          expect(clouds(l).size + rest[:label][/\d+/].to_i).to eq(11), "h #{h}"
        end
        expect(counted).to be > 10
      end

      it 'leaves the creatures in the middle while there is room' do
        without = pictures(drawn([foe('1')])).first
        expect(pictures(hazy(['web'], list: [foe('1')])).first[:x]).to eq(without[:x])
      end

      it 'keeps every layer inside, with a crowd, many hazards, a small part, and words' do
        names = ['gas cloud', 'web', 'fire cloud', 'frigid cyclone', 'black void']
        crowd = Array.new(15) { |i| foe(i.to_s) }
        [[600, 200], [160, 110], [90, 60], [1400, 320]].each do |w, h|
          [crowd, [], [foe('1')]].each do |list|
            [true, false].each do |named|
              layers = hazy(names, list: list, w: w, h: h, names: named)
              layers += hazy(names, list: list, w: w, h: h, names: named, hazard_test: true)
              expect(layers.reject { |ly| ly[:kind] == :region }.all? { |ly| ly[:x] >= 0 && ly[:y] >= 0 }).to be(true), "#{w}x#{h}"
              expect(layers.select { |ly| %i[image label].include?(ly[:kind]) }.flat_map { |ly| ly.values_at(:x, :y, :w, :h) }).to all(be_a(Integer))
              expect(layers.select { |ly| %i[image label].include?(ly[:kind]) }.map { |ly| [ly[:w], ly[:h]].min }.min).to be > 0
            end
          end
        end
        expect(words(hazy(names))).to include(/\A\+\d( more)?/)
      end

      it 'says so when there are no creatures, and still shows them' do
        layers = hazy(['web'], list: [])
        expect(words(layers)).to include('No creatures', 'Web')
      end

      it 'shows every one in the test, in pictures or in words' do
        layers = hazy([], hazard_test: true)
        expect(clouds(layers).size).to eq(suite.hazard_test_arts.size)
        expect(tips(layers).map { |r| r[:label] }).to include('Crimson mist (hazard)')
        expect(pictures(layers)).to eq([])
        allow(suite).to receive(:text_mode?).and_return(true)
        expect(words(hazy([], hazard_test: true)).join(' ')).to include(suite.hazard_test_name(suite.hazard_test_arts.last))
        expect(words(hazy(['web', 'web']))).to include('Web x2')
      end

      it 'reads each of them, and every creature, on the simple page' do
        bt = { list: Array.new(8) { |i| foe(i.to_s) }, hits: {}, names: true, health: 'numbers', hazards: ['web', 'web', 'frigid cyclone'] }
        said = suite.simple_read('battle', { battle: bt }, src)
        expect(said.count { |kind,| kind == :button }).to eq(8)
        expect(said.select { |kind,| kind == :text }.map { |_, t| t }.join("\n")).to match(/web x2/i).and match(/frigid cyclone/i)
        expect(said.join("\n").scan(/frigid cyclone/i).size).to eq(1) # once, not its tip as well
      end

      it 'is off until chosen, from its menu, and then the story leaves them to it' do
        allow(suite).to receive(:save_settings)
        was = suite.settings['battle-hazards']
        suite.settings['battle-hazards'] = false
        expect(suite.battle_state(shown, { list: [], hazards: ['web'] })).not_to have_key(:hazards)
        suite.dialog_handle([:dialog, :battle_set, 'battle-hazards', true])
        expect(suite.battle_state(shown, { list: [], hazards: ['web'] })).to include(hazards: ['web'], hazard_test: false)
        expect(suite.settings_catalog).to have_key('battle-hazards') if suite.settings_catalog.is_a?(Hash)
      ensure
        suite.settings['battle-hazards'] = was
      end
    end

    describe 'with your group along the top' do
      def pal(name, more = {}) = { name: name, status: nil, badge: nil, lich: nil, hp: [212, 250], away: false }.merge(more)
      def cells(layers) = layers.select { |ly| ly[:key].to_s.start_with?('grp_') }

      let(:pals) { [pal('Ally'), pal('Friend', status: 'stunned', badge: 'bolt.stun', hp: [40, 200]), pal('Healer', hp: nil), pal('Scout', hp: nil, away: true)] }

      around do |example|
        was = suite.settings['battle-group']
        Dir.mktmpdir('lode_group') { |dir| @dir = dir; example.run }
      ensure
        suite.settings['battle-group'] = was
        %i[@group_told @group_heard @group_asked].each { |v| suite.instance_variable_set(v, nil) }
      end

      before do
        stub_const('DATA_DIR', @dir)
        stub_const('Lode::XMLData', double(game: 'GSIV', room_count: 1))
        %i[@group_told @group_heard @group_asked].each { |v| suite.instance_variable_set(v, nil) }
        allow(suite).to receive(:save_settings)
      end

      def me(name, hp, pcs: [1])
        stub_const('Lode::Char', double(name: name, health: hp[0], max_health: hp[1]))
        stub_const('Lode::GameObj', double(loot: [], pcs: pcs))
        suite.instance_variable_set(:@group_told, nil)
      end

      it 'has each one by name, with their status, their health in numbers and a bar, and no profession' do
        layers = drawn([foe('1')], group: pals)
        expect(words(layers)).to include('Ally', '212/250', 'Friend', '40/200', 'Healer', 'Scout', 'away')
        expect(cells(layers).map { |r| r[:label] }).to eq(['Ally 212/250 - in your group', 'Friend 40/200 - stunned, in your group',
                                                           'Healer - in your group', 'Scout away - not in the room, in your group'])
        low = cells(layers).map { |r| r[:y2] }.max
        expect(pictures(layers).first[:y]).to be >= low
        expect(layers.select { |ly| ly[:kind] == :image && ly[:y] < low }.size).to eq(1) # the one status, nothing else
        expect(words(drawn([foe('1')], group: pals, health: 'percent'))).to include('85%')
      end

      it 'can have everyone in the room, your group first and in gold' do
        me('Boss', [90, 90])
        here = [{ name: 'Ally', group: true, badges: [], badge_lich: [] }, { name: 'Passer', group: false, status: 'stunned', badges: ['bolt.stun'], badge_lich: ['stun'] }]
        allow(suite).to receive(:group_nouns).and_return(%w[Ally Scout Boss])
        names = ->(group, room) { suite.battle_people({ list: here }, group: group, room: room).map { |pc| pc.values_at(:name, :group, :away) } }
        expect(names.(true, false)).to eq([['Ally', true, false], ['Scout', true, true]])
        expect(names.(false, true)).to eq([['Ally', true, false], ['Passer', false, false]])
        expect(names.(true, true)).to eq([['Ally', true, false], ['Scout', true, true], ['Passer', false, false]])
        layers = drawn([foe('1')], group: suite.battle_people({ list: here }, group: true, room: true), people: { group: true, room: true })
        ink = ->(name) { layers.find { |ly| ly[:text] == name }[:foreground] }
        expect([ink.('Ally'), ink.('Passer')]).to eq([suite::GOLD, suite::VALUE])
        expect(cells(layers).map { |r| r[:label] }).to include('Ally - in your group', 'Passer - stunned')
      end

      it 'names whoever has no room there' do
        many = Array.new(12) { |i| pal("P#{i}", group: false) }
        more = cells(drawn([foe('1')], group: many, people: { group: false, room: true })).last
        expect(more[:label]).to match(/\A\+(\d+) more: P\d+, .*P11\z/)
        expect(more[:label].scan('P').size).to eq(more[:label][/\d+/].to_i)
      end

      it 'is chosen on its own, and asks for the group too' do
        was = suite.settings['battle-room']
        suite.settings['battle-group'] = false
        allow(suite).to receive_messages(group_nouns: [], group_health: nil)
        expect(suite.battle_state(shown, {}, { list: [{ name: 'Passer' }] })[:group]).to be_nil
        suite.dialog_handle([:dialog, :battle_set, 'battle-room', true])
        state = suite.battle_state(shown, {}, { list: [{ name: 'Passer' }] })
        expect(state[:group].map { |pc| pc[:name] }).to eq(['Passer'])
        expect(state[:people]).to eq(group: false, room: true, hurt: true, align: 'center')
        allow(suite).to receive_messages(part_shown?: true, quiet_job: true)
        stub_const('Lode::Group', double(checked?: false))
        stub_const('Lode::Script', double(running?: false))
        allow(LodeCharManager).to receive(:open?).and_return(false)
        suite.group_ask
        expect(suite).to have_received(:quiet_job)
      ensure
        suite.settings['battle-room'] = was
      end

      it 'takes no room while it is off' do
        expect(drawn([foe('1')], group: nil, people: { group: false, room: false })).to eq(drawn([foe('1')]))
      end

      it 'keeps its place while nobody is there, and says so, so the creatures do not move when somebody comes' do
        none = drawn([foe('1')], group: [], people: { group: true, room: true })
        one = drawn([foe('1')], group: [pal('Ally')], people: { group: true, room: true })
        at = ->(layers) { layers.find { |ly| ly[:key] == 'tgt_1' }.values_at(:x1, :y1, :x2, :y2) }
        expect(words(none)).to include('No players')
        expect(at.(none)).to eq(at.(one))
        expect(at.(none)[1]).to be > at.(drawn([foe('1')]))[1]
        expect(words(drawn([], group: [], people: { group: false, room: true }))).to include('No players', 'No creatures')
      end

      it 'has no row for your group alone while you have none: its room is the creatures\'' do
        stub_const('LodeFilters', double(hidden_player_detected: false))
        stub_const('Char', double(name: 'Tester'))
        allow(suite).to receive(:group_nouns).and_return([])
        was = %w[battle-group battle-room].to_h { |k| [k, suite.settings[k]] }
        suite.settings.merge!('battle-group' => true, 'battle-room' => false)
        alone = suite.battle_state(shown, {}, { list: [{ name: 'Passer' }] })
        expect(alone).not_to have_key(:group)
        expect(alone[:people]).to include(group: true, room: false)
        expect(drawn([foe('1')], people: alone[:people])).to eq(drawn([foe('1')])) # nothing of it drawn, no room taken
        suite.settings['battle-room'] = true # with the room's players too, the place is kept
        expect(suite.battle_state(shown, {}, { list: [] })[:group]).to eq([])
      ensure
        suite.settings.merge!(was)
      end

      it 'says that someone is hiding when the room does, after whoever it shows' do
        stub_const('LodeFilters', double(hidden_player_detected: true))
        stub_const('Char', double(name: 'Tester'))
        allow(suite).to receive(:group_nouns).and_return([])
        suite.settings['battle-room'] = true
        state = suite.battle_state(shown, {}, { list: [] })
        expect(state[:group].map { |pc| pc[:name] }).to eq(['Someone is hiding'])
        expect(state[:group][0]).to include(hp: nil, away: false, unseen: true, badge: suite.status_icon('hidden'))
        layers = drawn([foe('1')], group: state[:group], people: state[:people])
        expect(words(layers)).to include('Someone is hiding')
        expect(words(layers)).not_to include('No players')
        expect(layers.find { |ly| ly[:text] == 'Someone is hiding' }[:foreground]).to eq(suite::CAPTION)
        here = suite.battle_state(shown, {}, { list: [{ name: 'Passer' }] })[:group].map { |pc| pc[:name] }
        expect(here).to eq(['Passer', 'Someone is hiding'])
        suite.settings.merge!('battle-room' => false, 'battle-group' => true)
        expect(suite.battle_state(shown, {}, { list: [] })[:group].map { |pc| pc[:name] }).to eq(['Someone is hiding']) # with your group alone too
        suite.settings['battle-group'] = false
        expect(suite.battle_state(shown, {}, { list: [] })).not_to have_key(:group) # not with the players off
        suite.settings['battle-room'] = true
        suite.battle_test_set(true)
        expect(suite.battle_state(shown, {}, { list: [] })[:group].map { |pc| pc[:name] }).not_to include('Someone is hiding') # the test shows its own
        suite.battle_test_set(false)
        stub_const('LodeFilters', double(hidden_player_detected: false))
        expect(suite.battle_state(shown, {}, { list: [] })[:group]).to eq([])
      ensure
        suite.settings.merge!('battle-room' => false, 'battle-group' => true)
      end

      it 'keeps every layer inside, however many there are and however small it is' do
        [[600, 200], [160, 110], [90, 60], [30, 40], [1400, 320]].each do |w, h|
          [1, 4, 12, 30].each do |n|
            [false, true].each do |text|
              allow(suite).to receive(:text_mode?).and_return(text)
              layers = drawn([foe('1')], w: w, h: h, group: Array.new(n) { |i| pals[i % 4].merge(name: "Longestname#{i}") }, hazards: ['web'])
              solid = layers.select { |ly| %i[image label].include?(ly[:kind]) }
              expect(solid.flat_map { |ly| ly.values_at(:x, :y, :w, :h) }).to all(be_a(Integer))
              expect(solid.map { |ly| [ly[:w], ly[:h]].min }.min).to be > 0
              expect(layers.reject { |ly| ly[:kind] == :region }.all? { |ly| ly[:x] >= 0 && ly[:y] >= 0 }).to be(true), "#{w}x#{h} #{n}"
              expect(cells(layers).all? { |r| r[:x2] <= w && r[:x1] >= 0 }).to be(true)
              expect(layers.size).to be < 512
            end
          end
        end
        expect(words(drawn([foe('1')], group: Array.new(12) { |i| pal("P#{i}") }))).to include(/\A\+\d+ more\z/)
      end

      it 'says statuses in words as text, and each one once on the simple page' do
        allow(suite).to receive(:text_mode?).and_return(true)
        expect(words(drawn([foe('1')], group: pals))).to include('stunned')
        said = suite.simple_read('battle', { battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', group: pals } }, src).select { |kind,| kind == :text }.map { |_, t| t }
        expect(said.grep(/Friend/).size).to eq(1)
        expect(said.grep(/Friend/).first.scan('Friend').size).to eq(1)
      end

      describe 'and where each one of it is hurt' do
        let(:both) { { group: true, room: false, hurt: true } }
        let(:hurt) { { 'chest' => [0, 2], 'rightArm' => [2, 0], 'nsys' => [1, 0], 'leftLeg' => [3, 1], 'neck' => [0, 3] } }

        def lines(layers, n = 0)
          tip = layers.find { |ly| ly[:key] == "ghurt_#{n}" } or return []
          layers.select { |ly| ly[:kind] == :label && ly[:y] == tip[:y1] && ly[:x] >= tip[:x1] && ly[:x] < tip[:x2] }.sort_by { |ly| ly[:x] }
        end

        it 'says it in words under their bar: the wounds, then the scars, the worst first, each in its rank\'s color' do
          expect(suite.battle_hurt_items(hurt).map(&:first)).to eq(['L leg 3', 'R arm 2', 'nerves 1', 'neck scar 3', 'chest scar 2'])
          expect(suite.battle_hurt_items(hurt).map { |it| it[2, 2] }).to eq([[:wound, 3], [:wound, 2], [:wound, 1], [:scar, 3], [:scar, 2]])
          some = hurt.slice('chest', 'rightArm', 'nsys', 'leftLeg')
          layers = drawn([foe('1')], group: [pal('Ally', group: true, hurt: hurt, marks: [])], people: both)
          said = lines(drawn([foe('1')], group: [pal('Ally', group: true, hurt: some, marks: [])], people: both))
          expect(said.map { |ly| ly[:text] }).to eq(['L leg 3, ', 'R arm 2, ', 'nerves 1, ', 'chest scar 2'])
          expect(said.map { |ly| ly[:foreground] }).to eq([*suite::BADGE[:wound].values_at(2, 1, 0), suite::BADGE[:scar]])
          narrow = drawn([foe('1')], w: 236, group: [pal('Ally', group: true, hurt: hurt, marks: [])], people: both)
          expect(lines(narrow).map { |ly| ly[:text] }).to eq(['L leg 3, ', 'R arm 2, ', '+3']) # (no room for the last three)
          wide = ->(w) { cells(drawn([foe('1')], w: w, group: [pal('Ally', group: true, hurt: hurt, marks: [])], people: both)).first.then { |r| r[:x2] - r[:x1] } }
          expect(wide.(900)).to eq(suite::BATTLE_GROUP_WIDE - 10) # wider than without the line, which wants the room
          expect(cells(drawn([foe('1')], w: 900, group: [pal('Ally', group: true)], people: both.merge(hurt: false))).first.then { |r| r[:x2] - r[:x1] }).to eq(suite::BATTLE_GROUP_CELL[1] - 10)
          bar = layers.find { |ly| ly[:kind] == :rectangle && ly[:h] == suite::BATTLE_GROUP_BAR }
          expect(said.map { |ly| ly[:y] }.uniq).to eq([bar[:y] + suite::BATTLE_GROUP_BAR + 1])
          expect(said.each_cons(2).all? { |a, b| a[:x] + suite.text_w(a[:text], suite::BODY_SIZE).ceil <= b[:x] }).to be(true) # one after the other
          tip = layers.find { |ly| ly[:key] == 'ghurt_0' }[:label]
          expect(tip).to eq('Ally is hurt: left leg wound 3 over scar 1, right arm wound 2, nerves wound 1, neck scar 3, chest scar 2')
          expect(pictures(layers).first[:y]).to be >= said.first[:y] + suite.row_px # the creatures under it
          allow(suite).to receive(:mono?).and_return(true) # black and white: the wounds as the values, the scars as captions
          mono = lines(drawn([foe('1')], group: [pal('Ally', group: true, hurt: some, marks: [])], people: both))
          expect(mono.map { |ly| ly[:foreground] }).to eq(([suite::VALUE] * 3) + [suite::CAPTION])
        end

        it 'lets an Empath click a wound to take it over, each wound a button as wide as its words, and nobody else' do
          some = hurt.slice('rightArm', 'nsys', 'neck').merge('leftFoot' => [1, 0])
          group = [pal('Ally', group: true, hurt: some, marks: [])]
          plain = drawn([foe('1')], group: group, people: both)
          expect(plain.select { |ly| ly[:key].to_s.start_with?('gx_') }).to be_empty
          layers = drawn([foe('1')], group: group, people: both, transfer: true)
          takes = layers.select { |ly| ly[:key].to_s.start_with?('gx_') }
          expect(takes.map { |ly| ly[:key] }).to eq(%w[gx_Ally_rightArm gx_Ally_nsys gx_Ally_neck]) # (TRANSFER has no place for a foot)
          expect(takes.map { |ly| ly[:label] }).to eq(['transfer Ally right arm - right arm wound 2', 'transfer Ally nerves - nerves wound 1', 'transfer Ally neck - neck scar 3'])
          expect(takes).to all(include(activates: true))
          said = lines(layers)
          takes.first(2).zip(said.first(2)) { |take, word| expect([take[:x1], take[:x2] - take[:x1]]).to eq([word[:x], suite.text_w(word[:text], suite::BODY_SIZE).ceil]) }
          row = layers.find { |ly| ly[:key] == 'ghurt_0' }
          expect(takes.map { |ly| layers.index(ly) }.min).to be > layers.index(row) # over the row's own tip, so the click is theirs
          expect(takes.map { |ly| ly[:x2] }.max).to be <= row[:x2]
          bt = { transfer: true, group: group }
          expect(suite.battle_transfer_cmd('gx_Ally_rightArm', bt)).to eq('transfer Ally right arm')
          expect(suite.battle_transfer_cmd('gx_Ally_nsys', bt)).to eq('transfer Ally nerves')
          expect(suite.battle_transfer_cmd('gx_Ally_chest', bt)).to be_nil # not hurt there now
          expect(suite.battle_transfer_cmd('gx_Ally_leftFoot', bt)).to be_nil
          expect(suite.battle_transfer_cmd('gx_Other_rightArm', bt)).to be_nil # nobody shown
          expect(suite.battle_transfer_cmd('gx_Ally_rightArm', bt.merge(transfer: nil))).to be_nil
          healed = { transfer: true, group: [group[0].merge(hurt: { 'rightArm' => [0, 0] })] }
          expect(suite.battle_transfer_cmd('gx_Ally_rightArm', healed)).to be_nil # listed, with no wound or scar left
          expect(suite.battle_transfer_cmd('gx_Ally_rightArm', { transfer: true, group: [group[0].merge(away: true)] })).to be_nil
          expect(suite.battle_transfer_cmd('gx_Ally_rightArm;kill', bt)).to be_nil
          away = drawn([foe('1')], group: [group[0].merge(away: true)], people: both, transfer: true)
          expect(away.select { |ly| ly[:key].to_s.start_with?('gx_') }).to be_empty # not in the room: nothing to reach
          sent = []
          allow(suite).to receive(:put) { |cmd| sent << cmd }
          was = suite.model
          suite.model = { battle: bt }
          suite.handle_region('gx_Ally_rightArm')
          suite.handle_region('gx_Ally_chest')
          expect(sent).to eq(['transfer Ally right arm'])
        ensure
          suite.model = was if was
        end

        it 'offers it only to an Empath whose click on a wound cures, with the injuries showing' do
          was = suite.settings.slice('doll-click', 'battle-group', 'battle-group-hurt', 'battle-doll')
          suite.settings.merge!('battle-group' => true, 'battle-group-hurt' => true, 'doll-click' => 'auto')
          allow(suite).to receive(:battle_people).and_return([pal('Ally', group: true, hurt: hurt, marks: [])])
          state = -> { suite.battle_state(shown, { list: [] }) }
          stub_const('Stats', double(prof: 'Empath'))
          expect(state.()).to include(transfer: true)
          suite.settings['doll-click'] = 'off'
          expect(state.()).not_to have_key(:transfer)
          suite.settings['doll-click'] = 'tend'
          expect(state.()).not_to have_key(:transfer)
          suite.settings['doll-click'] = 'cure'
          expect(state.()).to include(transfer: true)
          suite.settings['battle-group-hurt'] = false
          expect(state.()).not_to have_key(:transfer)
          suite.settings['battle-group-hurt'] = true
          stub_const('Stats', double(prof: 'Warrior'))
          expect(state.()).not_to have_key(:transfer) # (cure chosen by hand is still not a transfer)
        ensure
          %w[doll-click battle-group battle-group-hurt battle-doll].each { |key| was.key?(key) ? suite.settings[key] = was[key] : suite.settings.delete(key) }
        end

        it 'counts those it has no room for, and never leaves its cell' do
          all = suite::BODY.keys.to_h { |area| [area, [2, 0]] }
          layers = drawn([foe('1')], w: 200, group: [pal('Ally', group: true, hurt: all, marks: [])], people: both)
          cell = layers.find { |ly| ly[:key] == 'ghurt_0' }
          said = lines(layers)
          expect(said.last[:text]).to match(/\A\+\d+\z/)
          expect(said.size - 1 + said.last[:text].to_i).to eq(suite::BODY.size)
          expect(said.last[:x] + suite.text_w(said.last[:text], suite::BODY_SIZE)).to be <= cell[:x2]
          expect(cell[:label].size).to be <= 200
          expect(suite.battle_hurt_items('tail' => [3, 0], 'head' => [0, 0], 'neck' => [1, 0]).map(&:first)).to eq(['neck 1']) # an area there is, and hurt
          tiny = []
          suite.battle_member_hurt(tiny, { name: 'Ally', hurt: all }, { x: 0, y: 0, w: 30, n: 0 })
          expect(tiny.filter_map { |ly| ly[:text] }.size).to eq(1) # (no room for one: how many there are)
          expect(tiny.first[:text]).to start_with('16')
        end

        it 'keeps a line for it from the start, hurt or not, so the creatures do not move when one of them is' do
          well = drawn([foe('1')], group: [pal('Ally', group: true, hurt: {}, marks: [])], people: both)
          sick = drawn([foe('1')], group: [pal('Ally', group: true, hurt: hurt, marks: [])], people: both)
          none = drawn([foe('1')], group: [], people: both)
          plain = drawn([foe('1')], group: [pal('Ally', group: true)], people: both.merge(hurt: false))
          at = ->(layers) { layers.find { |ly| ly[:key] == 'tgt_1' }.values_at(:y1, :y2) }
          expect(at.(well)).to eq(at.(sick))
          expect(at.(none)).to eq(at.(sick))
          expect(at.(sick)[0] - at.(plain)[0]).to eq(suite.row_px)
          expect(lines(well)).to eq([])
          expect(cells(well).first[:label]).to eq('Ally 212/250 - in your group, no injuries')
          unknown = drawn([foe('1')], group: [pal('Ally', group: true, hurt: nil, marks: [])], people: both) # in no LODE here, or an earlier one
          expect(cells(unknown).first[:label]).to eq('Ally 212/250 - in your group')
          expect(lines(plain)).to eq([])
          expect(cells(plain).first[:label]).to eq('Ally 212/250 - in your group')
          # with the room alone, the line is there once one of your group is
          room = { group: false, room: true, hurt: true }
          expect(at.(drawn([foe('1')], group: [pal('Passer', group: false)], people: room))).to eq(at.(plain))
          expect(at.(drawn([foe('1')], group: [pal('Passer', group: false), pal('Ally', group: true, hurt: {}, marks: [])], people: room))).to eq(at.(sick))
          # and your bars along the bottom leave the creatures the same room under it
          expect(suite.battle_group_tall({ group: nil, people: both })).to eq(0)
          expect(suite.battle_group_tall({ group: [], people: both })).to eq(suite.battle_member_h(true) + 2)
          expect(suite.battle_group_tall({ group: [], people: both.merge(hurt: false) })).to eq(suite.battle_member_h + 2)
        end

        it 'has every status of theirs before the name, as many as leave it room, and all of them in the tip' do
          marks = [{ icon: 'bolt.stun', lich: nil, name: 'stunned' }, { icon: 'drop.debuff', lich: nil, name: 'Bleeding' }, { icon: 'vial.debuff', lich: nil, name: 'Poisoned' },
                   { icon: 'plague.debuff', lich: nil, name: 'Diseased' }, { icon: 'web.debuff', lich: nil, name: 'Webbed' }, { icon: 'mute.debuff', lich: nil, name: 'Silenced' }]
          seen = lambda do |w|
            layers = drawn([foe('1')], w: w, group: [pal('Ally', group: true, hurt: {}, marks: marks)], people: both)
            cell = cells(layers).first
            [layers.select { |ly| ly[:kind] == :image && ly[:y] < cell[:y2] && ly[:x] >= cell[:x1] && ly[:x] < cell[:x2] }, layers.find { |ly| ly[:text].to_s.start_with?('Al') }, cell]
          end
          icons, name, cell = seen.(600)
          expect(icons.size).to eq(suite::BATTLE_GROUP_MARKS)
          expect(icons.map { |ly| ly[:x] }).to eq(icons.map { |ly| ly[:x] }.sort.uniq)
          expect(name[:x]).to be >= icons.last[:x] + icons.last[:w]
          expect(cell[:label]).to eq('Ally 212/250 - stunned, bleeding, poisoned, diseased, webbed, silenced, in your group, no injuries')
          expect(seen.(170)[0].size).to be_between(1, 3) # a narrow cell: fewer, so the name has room
          expect(seen.(170)[1][:text]).to start_with('Al')
          allow(suite).to receive(:text_mode?).and_return(true) # as text: in words after the name
          layers = drawn([foe('1')], group: [pal('Ally', group: true, hurt: hurt, marks: marks.first(2))], people: both)
          expect(words(layers)).to include('stunned, bleeding', 'L leg 3, ')
          expect(layers.count { |ly| ly[:kind] == :image && ly[:y] < cells(layers).first[:y2] }).to eq(0)
        end

        it 'stands in the middle, or at the side chosen, the empty row\'s words too' do
          two = [pal('Ally', group: true, hurt: {}, marks: []), pal('Friend', group: true, hurt: hurt, marks: [])]
          at = ->(side, list = two) { cells(drawn([foe('1')], w: 900, group: list, people: both.merge(align: side))).map { |r| [r[:x1], r[:x2]] } }
          left, mid, right, usual = at.('left'), at.('center'), at.('right'), at.(nil)
          expect(left.first[0]).to eq(4)
          expect(right.last[1]).to eq(900 - 4)
          expect(mid).to eq(usual)
          expect(mid.first[0] - 0).to be_within(10).of(900 - mid.last[1]) # as far from one edge as from the other
          expect([left, mid, right].map { |c| c[1][0] - c[0][0] }.uniq.size).to eq(1) # the same cells, moved
          expect(at.('up')).to eq(mid) # (nothing it knows: the middle)
          empty = ->(side) { drawn([foe('1')], w: 900, group: [], people: both.merge(align: side)).find { |ly| ly[:text] == 'No players' }[:align] }
          expect([empty.('left'), empty.('center'), empty.('right')]).to eq(%i[start center end])
          doll = { side: 'left', debuffs: true, buffs: true, hurt: true } # beside your doll: in the creatures' room, not over the doll
          layers = suite.l6_part_layers('battle', spec.busy_model.merge(wounds: {}, battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', doll: doll, group: two, people: both.merge(align: 'left') }), src, 900, 300)
          line = layers.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
          expect(cells(layers).first[:x1]).to eq(line[:x] + 1 + 4)
        end

        it 'is told by each one\'s own LODE with its health: the hurt areas and its statuses, not its spells' do
          me('Ally', [180, 250])
          fx = [{ name: 'Stunned', color: :debuff }, { name: 'Kneeling', color: :posture }, { name: 'Spirit Shield', color: :spell }, { name: 'Bleeding', color: :debuff },
                { name: 'Celerity', color: :buff }, { name: 'Hidden', color: :hidden }, { name: 'Dead', color: :dead }, { name: '<b>x</b>', color: :debuff }, { name: 'Bleeding', color: :debuff }]
          wounds = suite::BODY.keys.to_h { |area| [area, [0, 0]] }.merge('rightArm' => [2, 0], 'chest' => [0, 1], 'nsys' => [9, 0], 'tail' => [1, 1])
          allow(suite).to receive(:model).and_return({ wounds: wounds, suite: { effects: fx } })
          suite.group_tell
          said = JSON.parse(File.read(suite.group_file('Ally')))
          expect(said.keys).to eq(%w[hp at hurt st])
          expect(said['hp']).to eq([180, 250])
          expect(said['hurt']).to eq('rightArm' => [2, 0], 'chest' => [0, 1], 'nsys' => [3, 0])
          expect(said['st']).to eq(%w[Stunned Kneeling Bleeding Hidden Dead])
          expect(suite.group_read('Ally')).to include(hp: [180, 250], hurt: said['hurt'], st: said['st']) # and read by the others as it was told
          # told again at once when one of them changes, and not while nothing does
          allow(File).to receive(:write).and_call_original
          suite.group_tell
          expect(File).not_to have_received(:write)
          allow(suite).to receive(:model).and_return({ wounds: wounds.merge('rightArm' => [0, 1]), suite: { effects: fx } })
          suite.group_tell
          expect(File).not_to have_received(:write) # (no more than once a second)
          suite.instance_variable_get(:@group_told)[1] -= suite::GROUP_TELL
          suite.group_tell
          expect(JSON.parse(File.read(suite.group_file('Ally')))['hurt']).to include('rightArm' => [0, 1])
          allow(suite).to receive(:model).and_return(nil) # before the first page: health alone
          suite.instance_variable_get(:@group_told)[1] -= suite::GROUP_TELL
          suite.group_tell
          expect(JSON.parse(File.read(suite.group_file('Ally')))).to include('hurt' => {}, 'st' => [])
        end

        it 'trusts nothing in the file: each part is what it has to be, or is left out' do
          me('Boss', [90, 90])
          file = suite.group_file('Ally')
          FileUtils.mkdir_p(File.dirname(file))
          read = lambda do |more|
            File.write(file, JSON.generate({ 'hp' => [100, 250], 'at' => Time.now.to_i }.merge(more)))
            (suite.instance_variable_get(:@group_heard) || {}).delete('Ally')
            suite.group_read('Ally')
          end
          good = read.('hurt' => { 'rightArm' => [2, 0], 'chest' => [0, 1] }, 'st' => %w[Stunned Bleeding])
          expect(good).to include(hp: [100, 250], hurt: { 'rightArm' => [2, 0], 'chest' => [0, 1] }, st: %w[Stunned Bleeding])
          expect(suite.group_health('Ally')).to eq([100, 250])
          expect(read.({})).to include(hp: [100, 250], hurt: nil, st: nil) # an earlier LODE: its health, and nothing known of the rest
          odd = read.('hurt' => { 'rightArm' => [9, -4], 'tail' => [1, 0], 'chest' => ['2', 0], 'neck' => [1], 'head' => [0, 0], 'back' => [1, 2, 3], 'nsys' => 2, 'leftEye' => [1.5, 0], 'leftLeg' => [0, 2] },
                      'st' => ['Stunned', 7, nil, '<b>bold</b>', 'x' * 41, 'Stunned', ['Bleeding'], 'Wall of Thorns Poison 3', "Nature's Decay", 'Luminous Flight (1)', ''])
          expect(odd[:hurt]).to eq('rightArm' => [3, 0], 'leftLeg' => [0, 2])
          expect(odd[:st]).to eq(['Stunned', 'Wall of Thorns Poison 3', "Nature's Decay", 'Luminous Flight (1)'])
          expect(read.('hurt' => 'all of it', 'st' => 'Stunned')).to include(hp: [100, 250], hurt: nil, st: nil)
          expect(read.('hurt' => [['rightArm', [2, 0]]], 'st' => { 'Stunned' => true })).to include(hurt: nil, st: nil)
          expect(read.('st' => Array.new(40) { |i| "Effect #{i}" })[:st].size).to eq(suite::GROUP_STATUS_MOST)
          expect(read.('at' => Time.now.to_i - 61, 'hurt' => { 'rightArm' => [2, 0] })).to be_nil # old: none of it
          File.write(file, '[1, 2]')
          suite.instance_variable_get(:@group_heard)['Ally'][:read] = nil
          expect(suite.group_read('Ally')).to be_nil # (not what it writes: what it said before, which is old by now)
          read.('hurt' => { 'rightArm' => [2, 0] })
          File.delete(file)
          suite.instance_variable_get(:@group_heard)['Ally'][:read] = nil
          expect(suite.group_read('Ally')).to be_nil
          expect(suite.instance_variable_get(:@group_heard)['Ally']).to include(hp: nil, hurt: nil, st: nil)
        end

        it 'shows what the room shows of them, then what they tell, one condition once' do
          stub_const('Lode::LichArt', Module.new { def self.effect(name) = { 'Bleeding' => 'bleeding' }[name] })
          room = { status: 'stunned', badges: ['bolt.stun'], badge_lich: ['stun'] }
          marks = suite.group_marks(room, ['Stunned', 'Bleeding', 'Kneeling', 'Wall of Thorns Poison 3', 'Unheard Of', 'Poisoned', 'Dead', 'Hidden'])
          expect(marks.map { |mk| mk[:icon] }).to eq(%w[bolt.stun drop.debuff kneel.posture vial.debuff bang.debuff vial.debuff skull.dead unseen.hidden]) # stunned once
          expect(marks.map { |mk| mk[:name] }).to eq(['stunned', 'Bleeding', 'Kneeling', 'Wall of Thorns Poison 3', 'Unheard Of', 'Poisoned', 'Dead', 'Hidden'])
          expect(marks.map { |mk| mk[:lich] }).to eq(['stun', 'bleeding', nil, 'poisoned', nil, nil, nil, nil])
          expect(suite.group_marks({}, nil)).to eq([])
          expect(suite.group_marks({ badges: [] }, ['Prone'])).to eq([{ icon: 'down.posture', lich: nil, name: 'Prone' }])
          expect(suite.group_marks(room, Array.new(40) { |i| "E#{i}" }).size).to eq(suite::GROUP_STATUS_MOST + 1) # the room's, and no more than a character tells
          specs = suite.group_marks({}, suite::DEBUFF_GLYPHS.keys + suite::GROUP_POSTURES.keys).map { |mk| mk[:icon] }
          expect(specs).to all(match(/\A[a-z]+\.(?:debuff|posture|dead|hidden)\z/)) # only pictures LODE has
        end

        it 'keeps two statuses that only share a picture apart, and names each in the tip' do
          allow(suite::LichArt).to receive(:effect).and_return(nil)
          names = ->(room, told) { suite.group_marks(room, told).map { |mk| mk[:name] } }
          expect(names.({}, %w[Dazed Vertigo Disoriented])).to eq(%w[Dazed Vertigo Disoriented]) # one spiral each
          expect(names.({}, %w[Frenzy Burning])).to eq(%w[Frenzy Burning])
          expect(names.({}, %w[Crippled Staggered Terrified])).to eq(%w[Crippled Staggered Terrified]) # none has a picture of its own
          expect(names.({ status: 'hidden', badges: ['unseen.hidden'] }, %w[Blinded])).to eq(%w[hidden Blinded]) # hidden is not blinded
          # One condition under two names is there once: the room's word for it, or the first told.
          expect(names.({ status: 'hidden', badges: ['unseen.hidden'] }, %w[Hidden Hiding])).to eq(%w[hidden])
          expect(names.({ status: 'calmed', badges: ['moon.calmed'] }, %w[Calm])).to eq(%w[calmed])
          expect(names.({}, %w[Confused Confusion])).to eq(%w[Confused])
          # The room's own word for what they tell under another name.
          expect(names.({ status: 'held', badges: ['chain.held'] }, %w[Bind])).to eq(%w[held])
          expect(names.({ status: 'bound', badges: ['chain.held'] }, %w[Bind])).to eq(%w[bound])
          expect(names.({ status: 'unconscious', badges: ['zzz.sleep'] }, %w[Sleep])).to eq(%w[unconscious])
          expect(names.({ status: 'sleeping', badges: ['zzz.sleep'] }, %w[Sleep])).to eq(%w[sleeping])
          expect(names.({ status: 'lying down', badges: ['down.prone'] }, %w[Prone])).to eq(['lying down'])
          expect(names.({ status: 'held', badges: ['chain.held'] }, %w[Sleep Bind Dazed])).to eq(%w[held Sleep Dazed]) # and nothing else of theirs
          expect(suite.group_same?({ icon: 'bang.debuff', name: 'held' }, { icon: 'zzz.debuff', name: 'Bind' })).to be(false) # another picture
          expect(names.({}, ['Crippled - Legs', 'Crippled - Right Limb', 'Crippled - Legs'])).to eq(['Crippled - Legs', 'Crippled - Right Limb'])
          expect(names.({}, ['Crippled', 'Crippled - Legs'])).to eq(['Crippled', 'Crippled - Legs']) # a name of several words is itself alone
          expect(suite.group_same?({ icon: 'bang.debuff', name: 'Web' }, { icon: 'bang.debuff', name: 'Webbed' })).to be(true)
          expect(suite.group_same?({ icon: 'bang.debuff', name: 'Ed' }, { icon: 'bang.debuff', name: 'Eden' })).to be(false) # too short to tell
          expect(suite.group_same?({ icon: 'drop.debuff', name: 'Bleeding' }, { icon: 'drops.debuff', name: 'Bleeding' })).to be(false) # another picture

          marks = suite.group_marks({ status: 'hidden', badges: ['unseen.hidden'] }, %w[Blinded Dazed Vertigo])
          layers = drawn([foe('1')], w: 900, group: [pal('Ally', group: true, hurt: {}, marks: marks)], people: { group: true, room: false, hurt: true, align: 'center' })
          tip = layers.find { |ly| ly[:key] == 'grp_0' }[:label]
          expect(tip).to include('hidden', 'blinded', 'dazed', 'vertigo')
          tight = drawn([foe('1')], w: 236, group: [pal('Ally', group: true, hurt: {}, marks: marks)], people: { group: true, room: false, hurt: true, align: 'center' })
          expect(tight.find { |ly| ly[:key] == 'grp_0' }[:label]).to include('hidden', 'blinded', 'dazed', 'vertigo') # whatever there is room to draw
        end

        it 'is your group\'s alone: nobody else in the room has it, whatever a file says of them' do
          me('Boss', [90, 90])
          allow(suite).to receive(:group_nouns).and_return(%w[Ally Scout Boss])
          here = [{ name: 'Ally', group: true, status: 'prone', badges: ['down.prone'], badge_lich: [nil] }, { name: 'Passer', group: false, badges: [], badge_lich: [] }]
          FileUtils.mkdir_p(suite.group_folder)
          %w[Ally Passer].each { |name| File.write(suite.group_file(name), JSON.generate('hp' => [50, 100], 'at' => Time.now.to_i, 'hurt' => { 'head' => [1, 0] }, 'st' => ['Bleeding'])) }
          all = suite.battle_people({ list: here }, group: true, room: true, hurt: true, align: 'left')
          expect(all.map { |pc| pc[:name] }).to eq(%w[Ally Scout Passer])
          expect(all[0]).to include(hp: [50, 100], hurt: { 'head' => [1, 0] }, group: true, away: false)
          expect(all[0][:marks].map { |mk| mk[:icon] }).to eq(%w[down.prone drop.debuff])
          expect(all[1]).to include(hp: nil, hurt: nil, marks: [], away: true) # not in LODE here: nothing known
          expect(all[2]).to include(hp: [50, 100], group: false)
          expect(all[2].keys).not_to include(:hurt, :marks)
          only = suite.battle_people({ list: here }, group: false, room: true, hurt: true) # the room alone: the one of your group in it has it
          expect(only.map { |pc| [pc[:name], pc.key?(:hurt)] }).to eq([['Ally', true], ['Passer', false]])
          expect(suite.battle_people({ list: here }, group: true, room: true, hurt: false).flat_map(&:keys)).not_to include(:hurt, :marks)
          expect(suite.battle_people({ list: here }, group: true, room: true).flat_map(&:keys)).not_to include(:hurt, :marks)
        end

        it 'is on until you turn it off, from the menu and SETTINGS, with the side they stand at, and goes back with the part' do
          keys = %w[battle-group battle-room battle-group-hurt battle-group-align]
          was = keys.to_h { |k| [k, suite.settings[k]] }
          allow(suite).to receive_messages(group_nouns: [], group_read: nil, msg: nil)
          stub_const('Lode::Char', double(name: 'Boss'))
          expect(suite::DEFAULT_SETTINGS.values_at(*keys)).to eq([false, false, true, 'center'])
          suite.settings.merge!(keys.zip([false, false, true, 'center']).to_h)
          expect(suite.battle_state(shown, {}, { list: [] })).not_to have_key(:group) # the injuries alone show nobody
          suite.dialog_handle([:dialog, :battle_set, 'battle-group', true])
          suite.dialog_handle([:dialog, :battle_set, 'battle-group-align', 'right'])
          suite.dialog_handle([:dialog, :battle_set, 'battle-group-align', 'top'])
          expect(suite.battle_state(shown, {}, { list: [] })[:people]).to eq(group: true, room: false, hurt: true, align: 'right')
          suite.settings['battle-group-align'] = 'top' # (a file from elsewhere)
          expect(suite.battle_state(shown, {}, { list: [] })[:people][:align]).to eq('center')
          suite.dialog_handle([:dialog, :battle_set, 'battle-group-hurt', false])
          expect(suite.battle_state(shown, {}, { list: [] })[:people]).to include(hurt: false)
          expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*keys)
          menu = lambda do
            tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
            suite.style_menus(tb, Queue.new, ['battle'], {}, battle: suite.battle_state(shown, {}, { list: [] }))
            tree = tb.build
            sub = tree.each.find { |c| c.props[:key] == 'battle-people-menu' }
            [sub, sub.each.select { |c| c.type == :button }.to_h { |c| [c.props[:key], c.props.values_at(:checked, :disabled)] }]
          end
          sub, buttons = menu.()
          expect(sub.props).to include(menu: 'submenu', label: 'Players along the top')
          expect(buttons).to eq('battle-group' => [true, false], 'battle-room' => [false, false], 'battle-group-hurt' => [false, false],
                                'battle-people-left' => [false, false], 'battle-people-center' => [true, false], 'battle-people-right' => [false, false],
                              'battle-people-doll' => [false, false])
          suite.settings.merge!('battle-group' => false, 'battle-group-hurt' => true, 'battle-group-align' => 'left')
          expect(menu.()[1]).to include('battle-group' => [false, false], 'battle-group-hurt' => [true, true], 'battle-people-left' => [true, true], 'battle-people-center' => [false, true])
          suite.settings.merge!('battle-group-hurt' => false, 'battle-group-align' => 'left')
          suite.part_reset('battle')
          expect(suite.settings.values_at('battle-group-hurt', 'battle-group-align')).to eq([true, 'center'])
        ensure
          suite.settings.merge!(was)
        end

        it 'is in the test too, so you can see it with no group' do
          suite.settings['battle-group-hurt'] = true
          test = suite.battle_test_group
          expect(test.map { |pc| pc[:hurt] }).to eq([{}, { 'rightArm' => [2, 0], 'nsys' => [1, 0] }, { 'leftLeg' => [3, 0], 'chest' => [0, 2] }, nil])
          expect(test[1][:marks].map { |mk| mk[:icon] }).to eq(%w[bolt.stun drop.debuff])
          layers = drawn([foe('1')], w: 900, group: test, people: both)
          expect(words(layers)).to include('R arm 2, ', 'nerves 1', 'L leg 3, ', 'chest scar 2')
          suite.settings['battle-group-hurt'] = false
          expect(suite.battle_test_group.flat_map(&:keys)).not_to include(:hurt, :marks)
        ensure
          suite.settings['battle-group-hurt'] = true
        end

        it 'lets an Empath click a wound of a real member, and none of the test\'s made-up ones' do
          was = suite.settings.slice('battle-group', 'battle-group-hurt')
          suite.settings.merge!('battle-group' => true, 'battle-group-hurt' => true)
          allow(suite).to receive_messages(battle_transfers?: true, battle_people: [{ name: 'Ally', hurt: { 'rightArm' => [2, 0] } }])
          look = ->(test) { allow(suite).to receive_messages(battle_test?: test, battle_test_now: {}, part_read?: true); suite.battle_state({ rects: { 'battle' => [0, 0, 600, 300] } }, nil) }
          expect([look.(false)[:transfer], look.(true)[:transfer]]).to eq([true, nil])
        ensure
          suite.settings.merge!(was)
        end
      end

      it 'lets your own characters tell each other their health, and drops what is old, half written or gone' do
        me('Ally', [180, 250])
        suite.group_tell
        me('Boss', [90, 90])
        expect(suite.group_health('Ally')).to eq([180, 250])
        file = suite.group_file('Ally')
        again = lambda do |text|
          text ? File.write(file, text) : File.delete(file)
          suite.instance_variable_get(:@group_heard)['Ally'][:read] = nil
          suite.group_health('Ally')
        end
        expect(again.('{"hp":[1')).to eq([180, 250])
        expect(again.('{"hp":["x",5],"at":1}')).to eq([180, 250])
        expect(again.(JSON.generate(hp: [300, 250], at: Time.now.to_i))).to eq([250, 250])
        expect(again.(JSON.generate(hp: [100, 250], at: Time.now.to_i - 61))).to be_nil
        expect(again.(nil)).to be_nil
        expect(['../Ally', 'Ally.x', 'Al ly', '', nil].map { |name| suite.group_file(name) }.compact).to eq([]) # a name, never a path
      end

      it 'writes nothing alone, no more than once a second, and takes its file along when it ends' do
        me('Ally', [180, 250], pcs: [])
        suite.group_tell
        expect(File.exist?(suite.group_file('Ally'))).to be(false)
        me('Ally', [180, 250])
        allow(File).to receive(:write).and_call_original
        3.times { suite.group_tell }
        expect(File).to have_received(:write).once
        suite.group_stop
        expect(File.exist?(suite.group_file('Ally'))).to be(false)
      end

      it 'lists the group without you, whoever is out of the room too, and only when chosen' do
        me('Boss', [90, 90])
        allow(suite).to receive(:group_nouns).and_return(['Boss', 'Ally', '', 'Scout'])
        players = { list: [{ name: 'Ally', status: 'prone', badges: ['down.prone'], badge_lich: [nil], group: true }, { name: 'Stranger', badges: [] }] }
        suite.settings['battle-group'] = false
        expect(suite.battle_state(shown, {}, players)).not_to have_key(:group)
        suite.dialog_handle([:dialog, :battle_set, 'battle-group', true])
        expect(suite.battle_state(shown, {}, players)[:group].map { |pc| pc.values_at(:name, :status, :away) }).to eq([['Ally', 'prone', false], ['Scout', nil, true]])
        suite.battle_test_set(true)
        expect(suite.battle_state(shown, {}, players)[:group].map { |pc| pc[:name] }).to eq(%w[First Second Third Fourth])
      end

      it 'knows the game\'s answer to that, so none of it reaches the story' do
        name = %(<a exist="-1" noun="Ally">Ally</a>)
        ["You are leading #{name}.", "You are grouped with #{name} who is leading.", 'You are not currently in a group.',
         "<indicator id='IconJOINED' visible='n'/>You are not currently in a group."].each { |line| expect(line).to match(suite::GROUP_ANSWER) }
        [%(#{name} says, "You are leading."), 'You are leading-edge.'.sub('leading', 'lead'), '[Bigshot: You are leading Ally.]'].each { |line| expect(line).not_to match(suite::GROUP_ANSWER) }
      end

      it 'asks the game who is in the group only while it shows and Lich does not know, once a minute' do
        me('Boss', [90, 90])
        stub_const('Lode::Script', double(running?: false))
        allow(LodeCharManager).to receive(:open?).and_return(false)
        allow(suite).to receive_messages(quiet_job: true, model: { l6: shown })
        known = true
        stub_const('Lode::Group', Class.new { define_singleton_method(:checked?) { known } })
        suite.settings['battle-group'] = true
        suite.group_ask
        expect(suite).not_to have_received(:quiet_job)
        known = false
        2.times { suite.group_ask }
        expect(suite).to have_received(:quiet_job).once
        suite.instance_variable_set(:@group_asked, nil)
        suite.settings['battle-group'] = false
        suite.group_ask
        expect(suite).to have_received(:quiet_job).once
      end
    end

    it 'finds the picture of a kind by its name, a boss too, whatever the hyphens' do
      art = suite::BattleArt
      expect(art.find(nil, 'niveous giant warg')).to eq('niveous_giant_warg')
      expect(art.find('Gigas shield-maiden')).to eq('gigas_shield_maiden')
      expect(art.find('glorious niveous giant warg')).to eq('niveous_giant_warg')
      expect(art.find('giant warg', 'warg')).to be_nil
      expect(art.url({ prefix: '/data/' }, 'gigas_shield_maiden')).to eq('/data/creatures/gigas_shield-maiden.png')
    end

    it 'reads only real pictures from its folder' do
      allow(suite::BattleArt).to receive(:all).and_call_original
      Dir.mktmpdir('lode_battle') do |dir|
        FileUtils.mkdir_p(File.join(dir, 'lode', 'creatures'))
        File.binwrite(File.join(dir, 'lode', 'creatures', 'cold-wyrm.png'), "\x89PNG\r\n\x1a\n\0\0\0\rIHDR".b + [30, 40].pack('NN') + 'rest')
        File.binwrite(File.join(dir, 'lode', 'creatures', 'cut_short.png'), "\x89PNG".b)
        File.binwrite(File.join(dir, 'lode', 'creatures', 'not_one.png'), 'x' * 40)
        stub_const('DATA_DIR', dir)
        suite::BattleArt.instance_variable_set(:@all, nil)
        expect(suite::BattleArt.all).to eq('cold_wyrm' => ['cold-wyrm.png', 30, 40])
      ensure
        suite::BattleArt.instance_variable_set(:@all, nil)
      end
    end

    describe 'the redrawn maps' do
      let(:pack) { suite::MapPack }
      let(:dir) { Dir.mktmpdir('lode_map_pack') }
      let(:room) { Struct.new(:id, :image, :image_coords, :tags, :title, :wayto) }
      let(:rooms) do
        [nil, room.new(1, 'old.png', [1, 1, 2, 2], ['meta:mapname:Old', 'inn'], ['[A]'], {}), room.new(2, 'old.png', [3, 3, 4, 4], ['bank'], ['[B]'], {}),
         room.new(3, nil, nil, [], ['[C]'], {}), room.new(4, 'old.png', [5, 5, 6, 6], [], ['[D]'], {})]
      end
      let(:set) { redrawn('town_environs', { '2' => [10, 10, 30, 30], '3' => [50, 50, 70, 70], '99' => [0, 0, 1, 1] }).merge(redrawn('inn_redrawn', { '1' => [5, 5, 9, 9] })) }
      let(:settings) { { 'regional-maps' => true } }
      let(:vars) { %i[@said @step @job @on @before @have @script @seen @keeper] }
      let(:map_vars) { %i[@map @rooms @images @marks @tag_lists @exit_map @exit_view @exit_words @mapdata @mapdata_lock @followed_count] }

      before do
        list = rooms
        stub_const('DATA_DIR', dir)
        stub_const('MAP_DIR', File.join(dir, 'maps'))
        FileUtils.mkdir_p(File.join(dir, 'maps'))
        stub_const('Room', Module.new)
        Room.define_singleton_method(:list) { list }
        stub_const('Script', Module.new)
        allow(suite).to receive(:msg)
        allow(suite).to receive(:settings).and_return(settings)
        Script.define_singleton_method(:running?) { |_| false }
        @saved = map_vars.to_h { |v| [v, ::LodeMap.instance_variable_get(v)] }
        ::LodeMap.instance_variable_set(:@mapdata_lock, Mutex.new)
        %i[@rooms @images @marks @tag_lists].each { |v| ::LodeMap.instance_variable_set(v, {}) }
        vars.each { |v| pack.instance_variable_set(v, nil) }
      end

      after do
        @saved.each { |v, val| ::LodeMap.instance_variable_set(v, val) }
        vars.each { |v| pack.instance_variable_set(v, nil) }
        FileUtils.rm_rf(dir)
      end

      def png(text = '', w = 100, h = 90) = "\x89PNG\r\n\x1a\n\0\0\0\rIHDR".b + [w, h].pack('NN') + "\x08\x03\0\0\0#{text}rest".b

      # One map as it is in the download.
      def redrawn(key, boxes, text = 'a', **more)
        full = png("#{key}#{text}")
        bare = png("#{key}#{text} plain")
        map = { image: "#{key}.png", md5: Digest::MD5.hexdigest(full), title: "#{key} title", short: key, plain: "#{key}_plain.png", plain_md5: Digest::MD5.hexdigest(bare), rooms: boxes, **more }
        { "rooms/#{key}.json" => JSON.generate(map), "maps/#{key}.png" => full, "maps/#{key}_plain.png" => bare }
      end

      def packed(files)
        out = StringIO.new(String.new(encoding: Encoding::BINARY))
        Zlib::GzipWriter.wrap(out) do |gz|
          Gem::Package::TarWriter.new(gz) do |tar|
            files.each { |name, data| data == :link ? tar.add_symlink(name, '../lich.db3', 0o644) : tar.add_file_simple(name, 0o644, data.bytesize) { |io| io.write(data) } }
          end
          gz.finish
        end
        out.string
      end

      def here = Dir.glob('{maps,regional_maps}/*', base: dir).sort

      # As long after the last file as it takes to count as settled.
      def settled(secs = 10) = (t = Time.now - secs) && File.utime(t, t, pack.folder)

      it 'downloads them once, each file where it belongs' do
        bytes = packed({ 'NOTICE.txt' => 'who drew them' }.merge(set))
        allow(suite::CreatureArt).to receive(:get) do |url, _most, &progress|
          next JSON.generate(assets: [{ name: pack::PACK, state: 'uploaded', size: bytes.bytesize, digest: "sha256:#{Digest::SHA256.hexdigest(bytes)}", browser_download_url: 'https://github.com/x/maps' }]) if url == pack::RELEASE

          progress.call(bytes.bytesize / 2)
          expect(pack.instance_variable_get(:@step)).to eq('50%').or eq('49%')
          bytes
        end
        pack.run
        expect(pack.view[:said]).to eq('Maps: 2 new or changed, 2 in all.')
        expect(here).to eq(%w[maps/inn_redrawn.png maps/inn_redrawn_plain.png maps/town_environs.png maps/town_environs_plain.png
                              regional_maps/NOTICE.txt regional_maps/inn_redrawn.json regional_maps/pack.txt regional_maps/town_environs.json])
        set.each { |name, data| expect(File.binread(pack.place_of(name))).to eq(data.b) }
        pack.run
        expect(pack.view[:said]).to eq('You have the newest maps (2).')
        expect(suite::CreatureArt).to have_received(:get).exactly(3).times
      end

      it 'says so when GitHub has none or the file is not whole' do
        allow(suite::CreatureArt).to receive(:get).and_return('{"assets":[]}')
        pack.run
        expect(pack.view[:said]).to include('there are none on GitHub yet')
        allow(suite::CreatureArt).to receive(:offer).and_return(url: 'x', size: 3, sha: 'a' * 64)
        allow(suite::CreatureArt).to receive(:get).and_return('abc')
        pack.run
        expect(pack.view[:said]).to include('did not arrive whole')
        expect(here).to be_empty
      end

      it 'takes a newer set over an older one, keeps a map of your own, and drops the rooms of a map that is gone' do
        mine = redrawn('town_environs', { '2' => [1, 1, 2, 2] }, 'mine')
        FileUtils.mkdir_p(pack.folder)
        mine.each { |name, data| File.binwrite(pack.place_of(name), data) }
        expect(pack.take(packed(set), 'a' * 64)).to eq(all: 2, new: 1, kept: 1)
        newer = redrawn('town_environs', { '2' => [7, 7, 9, 9] }, 'b').merge(redrawn('guild_redrawn', { '1' => [1, 1, 5, 5] }))
        expect(pack.take(packed(newer), 'b' * 64)).to eq(all: 2, new: 1, kept: 1)
        expect(File.binread(pack.place_of('maps/town_environs.png'))).to eq(mine['maps/town_environs.png'])
        expect(here.grep(/json/)).to eq(%w[regional_maps/guild_redrawn.json regional_maps/town_environs.json])
      end

      it 'does not take a picture Windows would not replace for one of your own' do
        pack.take(packed(set), 'a' * 64)
        newer = redrawn('town_environs', { '2' => [7, 7, 9, 9] }, 'b').merge(redrawn('inn_redrawn', { '1' => [5, 5, 9, 9] }, 'b'))
        allow(suite::Art).to receive(:place).and_wrap_original { |place, path, data| place.call(path, data) unless path.end_with?('inn_redrawn.png') }
        expect { pack.take(packed(newer), 'b' * 64) }.to raise_error('maps/inn_redrawn.png is in use; try again')
        expect(pack.note[0]).to eq('a' * 64)
        allow(suite::Art).to receive(:place).and_call_original
        expect(pack.take(packed(newer), 'b' * 64)).to include(all: 2, kept: 0)
        newer.each { |name, data| expect(File.binread(pack.place_of(name))).to eq(data.b) }
        # stopped part-way, and then a set that is newer still: what the stopped one wrote is not your own
        sets = %w[c d].map { |t| redrawn('a_redrawn', { '2' => [7, 7, 9, 9] }, t).merge(redrawn('inn_redrawn', { '1' => [5, 5, 9, 9] }, t)) }
        pack.take(packed(redrawn('a_redrawn', { '2' => [7, 7, 9, 9] }).merge(redrawn('inn_redrawn', { '1' => [5, 5, 9, 9] }))), 'c' * 64)
        allow(suite::Art).to receive(:place).and_wrap_original { |place, path, data| place.call(path, data) unless path.end_with?('inn_redrawn.png') }
        expect { pack.take(packed(sets[0]), 'd' * 64) }.to raise_error(/in use/)
        allow(suite::Art).to receive(:place).and_call_original
        expect(pack.take(packed(sets[1]), 'e' * 64)).to eq(all: 2, new: 2, kept: 0)
      end

      it 'writes nothing when anything in the file is not one of its maps' do
        other = redrawn('inn_redrawn', { '1' => [5, 5, 9, 9] })
        sound = redrawn('x_redrawn', { '1' => [5, 5, 9, 9] })
        elsewhere = sound.to_h { |name, data| [name.sub('rooms/', 'rooms/../'), data] } # a sound room file, named out of its folder
        expect(elsewhere.keys).to include('rooms/../x_redrawn.json')
        [{ '../evil.png' => png }, { 'maps/../../evil_redrawn.png' => png }, { 'maps/wl-wehnimers.png' => png }, { 'maps/x_redrawn.png' => :link }, { 'maps/x_redrawn.png' => 'puts 1' * 20 },
         { 'maps/x_redrawn.png' => png }, { 'maps/x_redrawn.png' => png('', 20_000, 9) }, { 'rooms/x_redrawn.json' => '[1]' }, { 'rooms/x_redrawn.json' => '{' }, { 'x_redrawn.lic' => 'exit' },
         { 'rooms/x_redrawn.json' => other['rooms/inn_redrawn.json'] }, elsewhere, other.merge('maps/inn_redrawn.png' => png('another')), other.merge('maps/inn_redrawn_plain.png' => png('another')),
         redrawn('bad_redrawn', { '1' => [1, 2, 3] }), redrawn('bad_redrawn', { '1; exit' => [1, 2, 3, 4] })].each do |bad|
          expect { pack.take(packed(redrawn('town_environs', {}).merge(bad)), 'a' * 64) }.to raise_error(RuntimeError), bad.keys.inspect
          expect(here).to be_empty, bad.keys.inspect
        end
        expect { pack.take(packed({}), 'a' * 64) }.to raise_error('the file is empty')
        stub_const('Lode::MapPack::MOST', 300)
        expect { pack.take(packed(set), 'a' * 64) }.to raise_error(/not a map/)
      end

      it 'puts them on their rooms, and the usual ones back when the choice is off' do
        before = rooms.compact.map { |r| [r.image, r.image_coords, r.tags.dup] }
        pack.tick
        expect(pack.view).to include(have: false, count: 0)
        pack.take(packed(set), 'a' * 64)
        pack.tick
        expect(pack.view[:count]).to eq(0) # written only now: it waits for the last file
        settled
        ::LodeMap.instance_variable_set(:@map, 'old.png')
        pack.tick
        expect(pack.view).to include(have: true, count: 2)
        expect(rooms.compact.map(&:image)).to eq(%w[inn_redrawn.png town_environs.png town_environs.png old.png])
        expect(rooms[3].image_coords).to eq([50, 50, 70, 70])
        expect(rooms[1].tags).to eq(['meta:mapname:inn_redrawn title', 'meta:mapshortname:inn_redrawn', 'meta:mapname:Old', 'inn'])
        expect(::LodeMap.mapdata[:names]).to include('town_environs' => 'town_environs title')
        settings['regional-maps'] = false
        pack.tick
        expect(rooms.compact.map { |r| [r.image, r.image_coords, r.tags] }).to eq(before)
        expect(::LodeMap.mapdata[:names].keys).to eq(['old'])
        expect(pack.view).to include(have: true, count: 0)
      end

      it 'puts them on again after a map database reload and after a newer set, and reads nothing in between' do
        pack.take(packed(set), 'a' * 64)
        settled
        allow(pack).to receive(:read_all).and_call_original
        3.times { pack.tick }
        expect(pack).to have_received(:read_all).once
        again = rooms.map { |r| r && room.new(r.id, 'old.png', [1, 1, 2, 2], [], r.title, {}) }
        rooms.clear # the database is being read
        2.times { pack.tick }
        rooms.replace(again)
        pack.tick
        expect(rooms[2].image).to eq('town_environs.png')
        rooms[3].image = 'somewhere.png' # by something else, and not ours to undo
        pack.take(packed(redrawn('town_environs', { '4' => [7, 7, 9, 9] }, 'b')), 'b' * 64)
        settled(20)
        pack.tick
        expect(rooms.compact.map(&:image)).to eq(%w[old.png old.png somewhere.png town_environs.png])
        allow(::LodeMap).to receive(:respond)
        ::LodeMap.fix_mode(true)
        expect(::LodeMap).to have_received(:respond).with(/switch the redrawn maps off first/)
        # ... and a fix begun before they were on: the second corner writes nothing, and fix mode ends
        ::LodeMap.instance_variable_set(:@fix_mode, true)
        ::LodeMap.instance_variable_set(:@fix_click, [1, 1, 'old.png'])
        box = rooms[4].image_coords.dup
        ::LodeMap.fix_click(60, 60)
        expect(::LodeMap).to have_received(:respond).with(/map fix: off\. The redrawn maps are on now/)
        expect([rooms[4].image_coords, ::LodeMap.instance_variable_get(:@fix_mode), ::LodeMap.instance_variable_get(:@fix_click)]).to eq([box, false, nil])
        pack.stop
        expect(rooms[4].image).to eq('old.png')
        # the maps off: both corners are one room's, or nothing is written
        here = rooms[1]
        allow(::LodeMap).to receive(:marker_room) { here }
        { :@fix_mode => true, :@map => 'old.png', :@rooms => {}, :@marks => {} }.each { |name, value| ::LodeMap.instance_variable_set(name, value) }
        ::LodeMap.fix_click(1, 1)
        here = rooms[2] # you walked on
        boxes = [rooms[1], rooms[2]].map { |r| r.image_coords.dup }
        ::LodeMap.fix_click(9, 9)
        expect(::LodeMap).to have_received(:respond).with(/the room is another one now/)
        expect([rooms[1], rooms[2]].map(&:image_coords)).to eq(boxes)
        ::LodeMap.fix_click(1, 1)
        ::LodeMap.fix_click(9, 9)
        expect(rooms[2].image_coords).to eq([1, 1, 9, 9])
      ensure
        %i[@fix_mode @fix_click @map @rooms @marks].each { |name| ::LodeMap.instance_variable_set(name, nil) }
      end

      it 'puts every room back as it was after an error or a stop halfway, time after time, and leaves out a room file that is not one' do
        before = rooms.compact.map { |r| [r.image, r.image_coords, r.tags.dup] }
        now = -> { rooms.compact.map { |r| [r.image, r.image_coords, r.tags] } }
        pack.take(packed(set), 'a' * 64)
        settled
        good = pack.read_all
        expect(good.size).to eq(2)
        # the second map breaks after its first room
        half = lambda do |after|
          all = good[1]['rooms']
          Object.new.tap { |o| o.define_singleton_method(:filter_map) { |&change| change.call(*all.first).tap { after.call } && [] } }
        end
        3.times do
          expect { pack.put_on([good[0], good[1].merge('rooms' => half.(-> { raise 'halfway' }))]) }.to raise_error('halfway')
          expect(now.call).to eq(before)
          expect(pack.view[:count]).to eq(0)
        end
        # the worker is stopped there: the stop waits until it has done with the rooms
        reached = Queue.new
        done = false
        worker = Thread.new do
          pack.put_on([good[0], good[1].merge('rooms' => half.(-> { reached << true; sleep 0.3; done = true }))])
          sleep 30
        end
        pack.instance_variable_set(:@keeper, worker)
        Timeout.timeout(5) { reached.pop }
        expect(now.call).not_to eq(before)
        Timeout.timeout(5) { pack.stop }
        expect([worker.alive?, done]).to eq([false, true])
        expect(now.call).to eq(before)
        # a file of the folder that is no room file is left out, and the others go on as before
        [{ 'rooms' => 'unfinished' }, good[0].merge('rooms' => { '1' => [1, 2, 3] }), good[0].merge('rooms' => { 'x' => [1, 2, 3, 4] }), good[0].merge('title' => nil), [1],
         good[0].merge('rooms' => { '9' * 30 => [1, 2, 3, 4] }), good[0].merge('image' => '../town_environs.png'), good[0].merge('plain' => 'a/b.png')].each_with_index do |bad, i|
          File.write(File.join(pack.folder, "zz#{i}.json"), JSON.generate(bad))
        end
        expect(pack.read_all).to eq(good)
        # (a picture is a file of the maps folder by its name alone, whether or not such a file is there)
        expect([{}, { 'image' => '../town_environs.png' }, { 'plain' => '../x.png' }, { 'plain' => 'C:/x.png' }].map { |part| pack.sound?(good[0].merge(part)) }).to eq([true, false, false, false])
        settled
        pack.tick
        expect(pack.view[:count]).to eq(2)
        settings['regional-maps'] = false
        pack.tick
        expect(now.call).to eq(before)
      end

      it 'leaves out a map whose picture is another one, and everything to ;regional_maps where that runs' do
        pack.take(packed(set), 'a' * 64)
        File.binwrite(pack.place_of('maps/inn_redrawn_plain.png'), 'x')
        settled
        pack.tick
        expect(rooms.compact.map(&:image)).to eq(%w[old.png town_environs.png town_environs.png old.png])
        Script.define_singleton_method(:running?) { |name| name == 'regional_maps' }
        settings['regional-maps'] = false
        pack.tick
        expect(rooms[2].image).to eq('town_environs.png')
        expect(pack.view).to include(script: true, have: true)
        # ... and the map fix writes nothing there either
        allow(::LodeMap).to receive(:respond)
        ::LodeMap.fix_mode(true)
        expect(::LodeMap).to have_received(:respond).with(/and stop ;regional_maps if it runs/)
        expect(::LodeMap.instance_variable_get(:@fix_mode)).not_to be(true)
      end

      it 'puts the rooms back when taking the maps off was cut short, and keeps a title a room had of its own' do
        pack.take(packed(set), 'a' * 64)
        settled
        good = pack.read_all
        first = rooms.compact.select { |r| good[0]['rooms'].key?(r.id.to_s) }.min_by(&:id)
        first.tags << "meta:mapname:#{good[0]['title']}" # the very title LODE adds, there before it
        before = rooms.compact.map { |r| [r.image, r.image_coords, r.tags.dup] }
        now = -> { rooms.compact.map { |r| [r.image, r.image_coords, r.tags] } }
        pack.put_on(good)
        expect(first.tags.count("meta:mapname:#{good[0]['title']}")).to eq(2)
        changed = rooms.compact.reject { |r| r.image == 'old.png' }
        expect(changed.size).to be > 1
        # (a worker Lich ended as it took a title off: the title is gone, and trying again takes none of the room's own)
        first.tags.delete_at(first.tags.index("meta:mapname:#{good[0]['title']}"))
        pack.untitle(pack.instance_variable_get(:@on))
        expect(first.tags.count("meta:mapname:#{good[0]['title']}")).to eq(1)
        fail_once = true
        changed.last.define_singleton_method(:image=) { |name| fail_once ? (fail_once = false; raise 'cut short') : super(name) }
        expect { pack.take_off }.to raise_error('cut short')
        expect(now.call).not_to eq(before)
        pack.stop
        expect(now.call).to eq(before)
        # a stop from inside the worker's own look ends the worker too
        stub_const('XMLData', double(game: 'GS3'))
        pack.start
        worker = pack.instance_variable_get(:@keeper)
        allow(pack).to receive(:tick) { pack.stop }
        Timeout.timeout(10) { worker.join }
        expect(now.call).to eq(before)
      end

      it 'keeps what the rooms were while ;regional_maps has them, for when the maps go off or on again' do
        before = rooms.compact.map { |r| [r.image, r.image_coords, r.tags.dup] }
        now = -> { rooms.compact.map { |r| [r.image, r.image_coords, r.tags] } }
        had = rooms.compact.sum { |r| r.tags.grep(/\Ameta:map/).size }
        pack.take(packed(set), 'a' * 64)
        settled
        pack.tick
        titled = rooms.compact.sum { |r| r.tags.grep(/\Ameta:map/).size }
        expect(titled).to be > had
        running = true
        Script.define_singleton_method(:running?) { |name| running && name == 'regional_maps' }
        2.times { pack.tick }
        expect(rooms.compact.sum { |r| r.tags.grep(/\Ameta:map/).size }).to eq(titled) # (that script looks for these very titles, and adds none while they are there)
        pack.stop # while it runs: the rooms are that script's to keep
        expect(now.call).not_to eq(before)
        running = false
        pack.tick # on again here, and once
        expect(rooms.compact.sum { |r| r.tags.grep(/\Ameta:map/).size }).to eq(titled)
        running = true
        pack.tick
        running = false
        settings['regional-maps'] = false
        redrawn_again = []
        allow(::LodeMap).to receive(:pictures_changed) { |names| redrawn_again << names }
        pack.tick
        expect(now.call).to eq(before)
        # (the map shown and its click boxes are made anew: a click on the old picture would go to another room)
        expect(redrawn_again.flatten).to include('town_environs.png', 'inn_redrawn.png')
      end
    end

    describe 'the download of the creature pictures' do
      let(:art) { suite::CreatureArt }
      let(:dir) { Dir.mktmpdir('lode_creature_art') }
      let(:here) { File.join(dir, 'lode', 'creatures') }
      let(:set) { { 'cold_wyrm.png' => png(30, 40), 'warg.png' => png(50, 20) } }

      before do
        stub_const('DATA_DIR', dir)
        allow(suite).to receive(:msg)
        allow(suite::BattleArt).to receive(:all).and_call_original
        suite::BattleArt.forget
        %i[@said @step @job].each { |v| art.instance_variable_set(v, nil) }
      end

      after do
        FileUtils.rm_rf(dir)
        suite::BattleArt.forget
        %i[@said @step @job].each { |v| art.instance_variable_set(v, nil) }
      end

      def png(w, h, more = '') = "\x89PNG\r\n\x1a\n\0\0\0\rIHDR".b + [w, h].pack('NN') + "\x08\x03\0\0\0rest#{more}".b

      def pack(files)
        out = StringIO.new(String.new(encoding: Encoding::BINARY))
        Zlib::GzipWriter.wrap(out) do |gz|
          Gem::Package::TarWriter.new(gz) do |tar|
            files.each { |name, data| data == :link ? tar.add_symlink(name, '../../lich.db3', 0o644) : tar.add_file_simple(name, 0o644, data.bytesize) { |io| io.write(data) } }
          end
          gz.finish
        end
        out.string
      end

      # GitHub, with this pack on it.
      def github(bytes, digest: "sha256:#{Digest::SHA256.hexdigest(bytes)}", size: bytes.bytesize, sent: bytes)
        asset = { name: art::PACK, state: 'uploaded', size: size, digest: digest, browser_download_url: 'https://github.com/x/pack' }
        allow(art).to receive(:get) do |url, _most, &progress|
          next JSON.generate(assets: [asset]) if url == art::RELEASE

          expect(url).to eq('https://github.com/x/pack')
          progress&.call(sent.bytesize / 2)
          sent
        end
      end

      def files = Dir.children(here).sort

      it 'puts them in their folder, for BATTLE to find at once, and fetches the same set only once' do
        github(pack(set))
        expect(art.view).to include(none: true, count: 0, busy: nil)
        art.run
        expect(files).to eq(%w[cold_wyrm.png pack.txt warg.png])
        expect(File.binread(File.join(here, 'warg.png'))).to eq(set['warg.png'])
        expect(suite::BattleArt.all).to eq('cold_wyrm' => ['cold_wyrm.png', 30, 40], 'warg' => ['warg.png', 50, 20])
        expect(art.view).to include(none: false, count: 2, said: 'Creature pictures: 2 new or changed, 2 in all.')
        art.run
        expect(art).to have_received(:get).exactly(3).times # GitHub's answer twice, the file once
        expect(art.view[:said]).to eq('You have the newest creature pictures (2).')
        File.delete(File.join(here, 'warg.png')) # one lost: fetched again
        art.run
        expect(files).to include('warg.png')
      end

      it 'puts the notice beside them: that they are AI-generated and not official' do
        github(pack({ 'NOTICE.txt' => 'AI-generated' }.merge(set)))
        art.run
        expect(files).to eq(%w[NOTICE.txt cold_wyrm.png pack.txt warg.png])
        expect(File.read(File.join(here, 'NOTICE.txt'))).to eq('AI-generated')
        expect(art.view).to include(count: 2, said: 'Creature pictures: 2 new or changed, 2 in all.')
        expect { art.unpack(pack({ 'NOTICE.txt' => 'x' * 20_001 }.merge(set))) }.to raise_error(/not a creature picture/)
        expect { art.unpack(pack({ 'NOTICE.txt' => :link }.merge(set))) }.to raise_error(/not a creature picture/)
        expect { art.unpack(pack('NOTICE.txt' => 'only this')) }.to raise_error('the file is empty')
      end

      it 'replaces what an earlier set brought, keeps a picture of your own, and deletes nothing' do
        FileUtils.mkdir_p(here)
        File.binwrite(File.join(here, 'warg.png'), png(9, 9, 'mine'))
        File.binwrite(File.join(here, 'my_pet.png'), png(8, 8))
        github(pack(set))
        art.run
        expect(art.view[:said]).to eq('Creature pictures: 1 new or changed, 2 in all. 1 of your own stayed as they are.')
        github(pack('cold_wyrm.png' => png(31, 41), 'warg.png' => png(51, 21)))
        art.run
        expect(suite::BattleArt.all['cold_wyrm']).to eq(['cold_wyrm.png', 31, 41])
        expect(suite::BattleArt.all['warg']).to eq(['warg.png', 9, 9])
        github(pack('cold_wyrm.png' => png(31, 41)))
        art.run
        expect(files).to eq(%w[cold_wyrm.png my_pet.png pack.txt warg.png])
      end

      it 'does not take a picture Windows would not replace for one of your own' do
        github(pack(set))
        art.run
        github(pack(set.merge('warg.png' => png(51, 21))))
        allow(suite::Art).to receive(:place) # refused, as while the page reads it
        art.run
        expect(art.view[:said]).to include('warg.png is in use; try again')
        allow(suite::Art).to receive(:place).and_call_original
        art.run
        expect(suite::BattleArt.all['warg']).to eq(['warg.png', 51, 21])
      end

      it 'does not take the pictures of a download that stopped part-way for your own' do
        sets = %w[one two three].to_h { |n| [n, { 'a.png' => png(1, 1, n), 'b.png' => png(2, 2, n), 'c.png' => png(3, 3, n), 'mine.png' => png(4, 4, n) }] }
        mine = png(9, 9, 'mine')
        FileUtils.mkdir_p(here)
        File.binwrite(File.join(here, 'mine.png'), mine)
        stop_at_b = -> { allow(suite::Art).to receive(:place).and_wrap_original { |place, path, data| place.call(path, data) unless path.end_with?('b.png') } }
        expect(art.take(pack(sets['one']), 'sha1')).to eq(all: 4, new: 3, kept: 1)
        stop_at_b.call # as Windows does while the page reads it
        expect { art.take(pack(sets['two']), 'sha2') }.to raise_error('b.png is in use; try again')
        allow(suite::Art).to receive(:place).and_call_original
        expect(art.note[0]).to eq('sha1') # not noted as here: it is asked for again
        expect(art.take(pack(sets['three']), 'sha3')).to eq(all: 4, new: 3, kept: 1)
        expect(%w[a b c mine].map { |n| File.binread(File.join(here, "#{n}.png")) }).to eq([*sets['three'].values.first(3), mine])
        # the first download of all, stopped the same way
        FileUtils.rm_rf(here)
        stop_at_b.call
        expect { art.take(pack(sets['one']), 'sha1') }.to raise_error(Errno::ENOENT) # no b.png to read back
        allow(suite::Art).to receive(:place).and_call_original
        expect(art.note[0]).to eq('')
        expect(art.take(pack(sets['two']), 'sha2')).to eq(all: 4, new: 4, kept: 0)
      end

      it 'writes nothing when anything in the file is not a creature picture' do
        big = png(10, 10, 'x' * art::EACH)
        [{ '../../evil.png' => png(1, 1) }, { 'sub/warg.png' => png(1, 1) }, { 'C:warg.png' => png(1, 1) }, { 'warg.rb' => png(1, 1) }, { "warg.png\n.rb" => png(1, 1) },
         { 'warg.png' => :link }, { 'warg.png' => 'puts 1' * 20 }, { 'warg.png' => '' }, { 'warg.png' => big }, { 'warg.png' => png(1025, 10) }, { 'warg.png' => png(0, 10) }].each do |bad|
          github(pack({ 'cold_wyrm.png' => png(30, 40) }.merge(bad)))
          art.run
          expect(art.view[:said]).to include('not a creature picture'), bad.keys.first
          expect(Dir.exist?(here)).to be(false), bad.keys.first
        end
        github(pack({}))
        art.run
        expect(art.view[:said]).to include('empty')
        stub_const('Lode::CreatureArt::MOST', 60)
        expect { art.unpack(pack(set)) }.to raise_error(/not a creature picture/) # more than the whole may hold
      end

      it 'takes only the file GitHub has the checksum of, whole' do
        good = pack(set)
        { { digest: nil } => 'no checksum', { digest: "md5:#{'a' * 32}" } => 'no checksum', { digest: "sha256:#{'a' * 64}" } => 'did not arrive whole',
          { sent: good[0..-2] } => 'did not arrive whole', { size: 0 } => 'a size it should not have', { size: art::MOST + 1 } => 'a size it should not have' }.each do |how, why|
          github(good, **how)
          art.run
          expect(art.view[:said]).to include(why), how.inspect[0, 60]
          expect(Dir.exist?(here)).to be(false)
        end
        allow(art).to receive(:get).and_return('{"assets":[]}')
        art.run
        expect(art.view[:said]).to include('there are none on GitHub yet')
      end

      # The web, address by address.
      def web(answers)
        allow(Net::HTTP).to receive(:start) do |host, _port, opts, &talk|
          expect(opts[:use_ssl]).to be(true)
          http = Object.new
          http.define_singleton_method(:request) do |asked, &blk|
            code, more, parts = answers.fetch("#{host}#{asked.path}")
            answer = Net::HTTPResponse::CODE_TO_OBJ[code].new('1.1', code, '')
            answer['location'] = more if more
            answer.define_singleton_method(:read_body) { |&each_part| parts.each(&each_part) }
            blk.call(answer)
          end
          talk.call(http)
        end
      end

      it 'follows GitHub to its own file hosts and nowhere else, and stops at the size' do
        web('github.com/a' => ['302', 'https://release-assets.githubusercontent.com/b', []], 'release-assets.githubusercontent.com/b' => ['200', nil, %w[ab cd]],
            'github.com/away' => ['302', 'https://example.com/b', []], 'github.com/plain' => ['302', 'http://github.com/a', []],
            'github.com/round' => ['302', '/round', []], 'github.com/gone' => ['404', nil, []], 'github.com/sick' => ['503', nil, []])
        seen = []
        expect(art.get('https://github.com/a', 4) { |n| seen << n }).to eq('abcd')
        expect(seen).to eq([2, 4])
        expect { art.get('https://github.com/a', 3) }.to raise_error(/larger than it should be/)
        %w[https://github.com/away https://github.com/plain https://github.com.example.com/a https://notgithub.com/a file:///C:/a].each do |url|
          expect { art.get(url, 9) }.to raise_error(/away from GitHub/), url
        end
        expect { art.get('https://github.com/round', 9) }.to raise_error(/in circles/)
        expect { art.get('https://github.com/gone', 9) }.to raise_error(/none on GitHub yet/)
        expect { art.get('https://github.com/sick', 9) }.to raise_error(/answered 503/)
      end

      it 'starts from the heading, the menu and SETTINGS, one at a time' do
        gate = Queue.new
        begun = Queue.new
        allow(art).to receive(:run) do
          begun << 1
          gate.pop
        end
        suite.handle_region('battle_art')
        expect(art.view[:busy]).to eq('asking')
        first = art.instance_variable_get(:@job)
        suite.dialog_handle([:dialog, :creature_art])
        expect(art.instance_variable_get(:@job)).to equal(first)
        gate << 1
        first.join
        expect(art.view[:busy]).to be_nil
        suite.dialog_handle([:dialog, :creature_art])
        gate << 1
        art.instance_variable_get(:@job).join
        expect(begun.size).to eq(2)
      end

      it 'offers them in the heading until there are some, and says how far it is' do
        bar = lambda do |view, w = 600|
          drawn([], w: w, art: { none: true, count: 0, busy: nil, said: nil }.merge(view)).select { |ly| ly[:text].to_s.include?('PICTURES') || ly[:key] == 'battle_art' }
        end
        expect(bar.({}).map { |ly| ly[:text] || ly[:key] }).to contain_exactly('GET PICTURES', 'battle_art')
        expect(bar.({ busy: '45%' }).filter_map { |ly| ly[:text] }).to eq(['PICTURES 45%'])
        expect(bar.({ busy: '45%' }).none? { |ly| ly[:activates] }).to be(true)
        expect(bar.({ none: false, count: 2 })).to be_empty
        expect(bar.({}, 90)).to be_empty # no room beside the title
      end

      it 'sees a set that another LODE downloaded' do
        now = Time.at(1_800_000_000)
        allow(Time).to receive(:now) { now }
        expect(suite.battle_kind('1', 'giant warg')[:art]).to be_nil
        art.take(pack(set), 'a' * 64)
        expect(suite::BattleArt.all).to eq({})
        now += suite::BattleArt::LOOK_SECONDS
        expect(suite::BattleArt.all.keys).to eq(%w[cold_wyrm warg])
        expect(suite.battle_kind('1', 'giant warg')[:art]).to eq('warg')
      end

      describe 'a ghost, whose first word takes the place of its kind\'s' do
        before do
          names = %w[masked_goliath_plunderer brawny_gigas_shield_maiden greater_moor_wight lesser_moor_wight ghostly_mara ice_hound orc]
          allow(suite::BattleArt).to receive(:all).and_return(names.to_h { |n| [n, ["#{n}.png", 300, 360]] })
          suite.instance_variable_set(:@battle_kinds, nil)
        end

        it 'has the picture of the living one' do
          names = ['ghostly goliath plunderer', 'spectral gigas shield-maiden', 'grizzled gigas shield-maiden', 'ghostly masked goliath plunderer', 'ghostly orc', 'ghostly mara']
          expect(names.map { |n| suite::BattleArt.find(nil, n) })
            .to eq(%w[masked_goliath_plunderer brawny_gigas_shield_maiden brawny_gigas_shield_maiden masked_goliath_plunderer orc ghostly_mara])
        end

        it 'has none when several kinds end the same, when one word is left, or behind any other word' do
          expect(['ghostly moor wight', 'ghostly hound', 'plump goliath plunderer', 'ghostly'].map { |n| suite::BattleArt.find(nil, n) }).to eq([nil] * 4)
        end

        it 'is drawn as large as the living one' do
          kind = Struct.new(:name, :height, :max_hp).new('masked goliath plunderer', 30, 500)
          stub_const('Lich::Gemstone::CreatureTemplate', Class.new { define_singleton_method(:all) { [kind] } })
          expect(suite.battle_kind('1', 'ghostly goliath plunderer')).to eq({ art: 'masked_goliath_plunderer', **suite.battle_size('masked_goliath_plunderer', kind) })
          expect(suite.battle_kind('1', 'ghostly goliath plunderer')[:grow]).not_to eq(suite.battle_size('masked_goliath_plunderer', nil)[:grow])
        end
      end

      it 'has the button of the redrawn maps in SETTINGS too' do
        suite.dialog_open('settings')
        page = lambda do |view|
          allow(suite::MapPack).to receive(:view).and_return({ have: false, count: 0, script: false, busy: nil, said: nil }.merge(view))
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
          tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, Queue.new, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
          tb.build.each.to_h { |c| [c.props[:key].to_s, c.props] }
        end
        expect(page.call({})['dlg_map_pack_get']).to include(label: 'Download the maps', disabled: false)
        expect(page.call({})['dlg_map_pack_m'][:content]).to include('If you save or upload the map database yourself, untick "Use the redrawn maps" first')
        expect(page.call({ have: true, count: 187 })['dlg_map_pack_get'][:label]).to eq('Look for new ones')
        expect(page.call({ have: true, count: 187 })['dlg_map_pack_said'][:content]).to eq('187 are on.')
        expect(page.call({ have: true })['dlg_map_pack_said'][:content]).to include('they are off')
        expect(page.call({ script: true, have: true })['dlg_map_pack_said'][:content]).to include(';regional_maps is running')
        expect(page.call({ busy: '45%' })['dlg_map_pack_get']).to include(label: 'Downloading: 45%', disabled: true)
        expect(suite.settings_section_fields(suite.dialog_view[:sections]).map { |f| f[:key] }).to include('regional-maps')
        allow(suite::MapPack).to receive(:fetch)
        suite.dialog_handle([:dialog, :map_pack])
        expect(suite::MapPack).to have_received(:fetch)
      ensure
        suite.dialog_close
      end

      it 'has its button in SETTINGS, which Okay does not save' do
        suite.dialog_open('settings')
        page = lambda do
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 't', title: 't')
          tb.overlay(key: 'l6', positioned: true) { LodeSpec.suite.dialog_box(self, Queue.new, LodeSpec.suite.dialog_view, 1.0, 1400, 900, 1400) }
          tb.build.each.to_h { |c| [c.props[:key].to_s, c.props] }
        end
        expect(page.call['dlg_creature_art_get']).to include(label: 'Download the pictures', disabled: false)
        art.take(pack(set), 'a' * 64)
        suite::BattleArt.forget
        expect(page.call['dlg_creature_art_get'][:label]).to eq('Look for new ones')
        expect(page.call['dlg_creature_art_said'][:content]).to eq('You have 2.')
        allow(art).to receive(:view).and_return(none: false, count: 2, busy: '45%', said: nil)
        expect(page.call['dlg_creature_art_get']).to include(label: 'Downloading: 45%', disabled: true)
        expect(suite.settings_section_fields(suite.dialog_view[:sections]).map { |f| f[:key] }.grep(/creature.art/)).to be_empty
      ensure
        suite.dialog_close
      end
    end

    it 'stands them side by side on one floor line, in proportion, statuses over the head and health under it' do
      l = drawn([foe('1', target: true, statuses: ['stunned'], badges: ['bolt.stun'], badge_lich: ['stun']), foe('2', grow: 0.6)])
      one, two = pictures(l)
      expect(one[:y] + one[:h]).to eq(two[:y] + two[:h])
      expect(one[:x] + one[:w]).to be <= two[:x]
      expect(one[:w] / one[:h].to_f).to be_within(0.03).of(1.2)
      expect(two[:h]).to be_within(1).of(one[:h] * 0.6)
      badge = l.find { |ly| ly[:src].to_s.include?('status/stun') }
      expect(badge[:y] + badge[:h]).to be <= one[:y]
      expect(badge[:x] + (badge[:w] / 2)).to be_within(2).of(one[:x] + (one[:w] / 2))
      bar = l.find { |ly| ly[:kind] == :rectangle && ly[:h] == suite.battle_bar_h && ly[:color] == suite.hp_color(0.75) }
      health = l.find { |ly| ly[:text] == '450/600' }
      name = l.find { |ly| ly[:text] == 'niveous giant warg' }
      expect([one[:y] + one[:h], bar[:y], health[:y], name[:y]]).to eq([one[:y] + one[:h], bar[:y], health[:y], name[:y]].sort)
      expect(name[:foreground]).to eq(suite::GOLD)
      expect(l.count { |ly| ly[:kind] == :marker }).to eq(1)
      expect(l.select { |ly| ly[:kind] == :region }.map { |ly| ly[:key] }).to eq(%w[tgt_1 tgt_2])
    end

    it 'lifts what flies off the floor' do
      up, down = pictures(drawn([foe('2', statuses: ['flying']), foe('3')]))
      expect(up[:y] + up[:h]).to be < down[:y] + down[:h]
    end

    it 'keeps every layer inside what a page takes, however many there are and however small it is' do
      hits = (1..30).to_h { |i| [i.to_s, Array.new(6) { |n| { id: i.to_s, n: n, amount: 40 + n, at: 1_800_000_000_000 + (n * 100) } }] }
      busy = { statuses: %w[stunned prone webbed rooted flying], badges: Array.new(5, 'bolt.stun'), badge_lich: Array.new(5, 'stun') }
      [[60, 28], [90, 60], [200, 120], [1000, 200], [1900, 900]].each do |w, h|
        [1.0, 3.0].each do |font|
          l = suite.with_font(font) { drawn((1..30).map { |i| foe(i.to_s, busy) }, w: w, h: h, hits: hits) }
          l.each do |ly|
            %i[x y w h x1 y1 x2 y2].each { |k| expect(ly[k]).to be_an(Integer), "#{k} #{ly}" if ly.key?(k) && ly[:kind] != :rectangle }
            expect(ly.values_at(:x, :y).min).to be >= 0, ly.to_s if %i[label marker].include?(ly[:kind])
            expect(ly.values_at(:w, :h).compact.min).to be >= 0, ly.to_s if ly[:w]
          end
        end
      end
      expect(words(drawn((1..30).map { |i| foe(i.to_s) }, w: 600))).to include('+21 more')
    end

    describe 'with more of a fight than one part holds' do
      let(:now) { 1_900_000_000_000 }

      before do
        skip 'this lich-5 checkout has no time-driven composite layers' unless suite.rt_clock?
        allow(suite).to receive(:battle_now) { @now || now }
        @was = suite.settings.dup
        suite.settings.merge!('design' => 'w5120x1440', 'board-w5120x1440' => {})
        suite.l6_save('battle', on: true)
        @view = suite.l6_view
      end

      after { suite.settings.replace(@was) if @was }

      def crowd(count, dead: 0)
        words = %w[stunned prone]
        Array.new(count) do |i|
          gone = i >= count - dead
          foe(i.to_s, statuses: words, badges: suite.creature_marks(words), badge_lich: suite.creature_liches(words), dead: gone, hp: gone ? nil : [450, 600])
        end
      end

      def strike(list, each)
        %i[@battle_hits @battle_reds].each { |name| suite.instance_variable_set(name, nil) }
        queue = Queue.new
        list.reject { |cr| cr[:dead] }.each { |cr| each.times { |n| suite.battle_hit(queue, { id: cr[:id], amount: 30 + n }) } }
      end

      # BATTLE's composite as the browser gets it: through the page and the TreeBuilder.
      def on_page(list, **more)
        group = Array.new(6) { |i| { name: "Friend#{i}", hp: [80, 150], group: true } }
        bt = { list: list, hits: suite.battle_hits_now, group: group, bars: 100, names: true, health: 'numbers' }.merge(more)
        tree = spec.build(spec.busy_model(l6: @view, design: 'w5120x1440', battle: bt), window: [5120, 1440])
        tree.each.select { |c| c.type.to_s == 'composite' }.map { |c| Array(c.props[:layers]) }.find { |ls| ls.any? { |ly| ly[:text].to_s == 'Friend0' } }
      end

      def spots(layers) = layers.select { |ly| ly[:kind].to_s == 'region' && ly[:key].to_s.start_with?('tgt_', 'loot_') }
      def places(layers) = spots(layers).select { |r| r[:key].to_s.start_with?('tgt_') }
      def damage(layers) = layers.select { |ly| ly[:text].to_s =~ /\A3\d\z/ && ly[:shown_from] }

      it 'keeps every creature to click, each over its own picture, and the dead in the heading, as hits arrive and run out' do
        [[14, 1, 2], [14, 6, 0], [18, 4, 3], [24, 3, 2], [26, 2, 0], [26, 8, 4]].each do |count, each, dead|
          name = "#{count} creatures, #{each} hits, #{dead} dead"
          list = crowd(count, dead: dead)
          strike(list, 0)
          quiet = on_page(list)
          strike(list, each)
          @now = now
          fight = on_page(list)
          @now = now + 60_000
          over = on_page(list)
          @now = nil
          alive, gone = list.partition { |cr| !cr[:dead] }
          keys = gone.first(1).map { |cr| "loot_#{cr[:id]}" } + alive.map { |cr| "tgt_#{cr[:id]}" } # (one noun: one count to click)
          expect(spots(quiet).map { |r| r[:key] }).to eq(keys), name
          expect([spots(fight), spots(over)]).to all(eq(spots(quiet))), name # none moved, none lost
          expect([quiet, fight, over].map(&:size)).to all(be <= suite::LAYER_LIMIT), name
          expect(damage(fight)).not_to be_empty, name
          expect(damage(quiet) + damage(over)).to be_empty, name
          pics = fight.select { |ly| ly[:kind].to_s == 'image' && ly[:src].to_s.include?('/creatures/') && !ly[:tint] }
          expect(pics.size).to eq(alive.size), name
          pics.zip(places(fight)).each { |pic, spot| expect(pic[:x] + (pic[:w] / 2)).to be_between(spot[:x1], spot[:x2]), name }
          expect(fight.map { |ly| ly[:text].to_s }.grep(/more\z/)).to be_empty, name
        end
      end

      it 'counts whom it leaves off, the same with hits or without, when there are too many' do
        list = crowd(60, dead: 5).map { |cr| cr.merge(badges: Array.new(5, 'bolt.stun'), badge_lich: Array.new(5, 'stun')) }
        counts = [0, 6].map do |each|
          strike(list, each)
          layers = on_page(list)
          expect(layers.size).to be <= suite::LAYER_LIMIT
          left = layers.filter_map { |ly| ly[:text].to_s[/\A\+(\d+) more\z/, 1] }
          expect(left.size).to eq(1)
          expect(places(layers).size + left.first.to_i).to eq(55) # (the five dead are a count in the heading)
          expect(places(layers).map { |r| r[:key] }).to eq(Array.new(places(layers).size) { |i| "tgt_#{i}" })
          expect(spots(layers).map { |r| r[:key] } - places(layers).map { |r| r[:key] }).to eq(['loot_55'])
          places(layers).size
        end
        expect(counts.uniq.size).to eq(1)
        expect(counts.first).to be > 20
      end

      it 'shows as many as the page holds, and counts the rest, when it is as wide as the screen' do
        @view = @view.merge(rects: { 'battle' => [0, 0, 5100, 300] })
        tips = ->(layers) { layers.map { |ly| ly[:key].to_s }.grep(/\A(mine|grp)_/) }
        strike([], 0)
        all = tips.(on_page(crowd(1)))
        expect(all.size).to be > 7
        [1, 3, 5].product([0, 6]).each do |marks, each|
          list = crowd(90).map { |cr| cr.merge(badges: Array.new(marks, 'bolt.stun'), badge_lich: Array.new(marks, 'stun')) }
          strike(list, each)
          layers = on_page(list)
          name = "#{marks} statuses, #{each} hits"
          # (a bar's numbers are one label or two, by where its fill ends, so the count is not to the layer)
          expect(layers.size).to be_between(suite::LAYER_LIMIT - 64, suite::LAYER_LIMIT), name
          left = layers.filter_map { |ly| ly[:text].to_s[/\A\+(\d+) more\z/, 1] }
          expect(left.size).to eq(1), name
          expect(spots(layers).size + left.first.to_i).to eq(90), name
          expect(spots(layers).size).to be > 20, name
          expect(tips.(layers)).to eq(all), name # nor is a tip of yours given up for them
        end
      end

      it 'has the damage in the TEXT look too, with no picture to turn red' do
        list = crowd(4)
        strike(list, 2)
        suite.apply_icon_sizes({ icons: 'text' })
        layers = drawn(list, hits: suite.battle_hits_now)
        expect(spots(layers).size).to eq(4)
        expect(damage(layers)).not_to be_empty
        expect(layers.select { |ly| ly[:tint] }).to be_empty
      ensure
        suite.apply_icon_sizes({})
      end

      it 'has every one of them on the simple page' do
        list = crowd(60)
        strike(list, 3)
        read = suite.simple_read('battle', { battle: { list: list, hits: suite.battle_hits_now, names: true, health: 'numbers' } }, src)
        expect(read.count { |kind, *| kind == :button }).to eq(60)
      end
    end

    it 'gives up steps, then a shadow, then the oldest hits, as the room for them runs out' do
      allow(suite).to receive(:rt_clock?).and_return(true)
      hits = { '1' => Array.new(4) { |n| { id: '1', n: n, amount: 5, at: 1000 + (n * 130), red: n.zero? } }, '2' => [{ id: '2', n: 0, amount: 5, at: 9000, red: true }] }
      look = lambda do |spare|
        plan = suite.battle_plan(hits, %w[1 2], spare)
        drawn = plan[:hits].sum { |_, each| each.size }
        cost = (drawn * plan[:steps] * (1 + plan[:shadows])) + plan[:reds].sum { |_, each| each.size }
        expect(cost).to be <= spare
        [plan[:steps], plan[:shadows], drawn]
      end
      most = suite::BATTLE_HIT_STEPS
      expect(look.((5 * most * 3) + 2)).to eq([most, 2, 5])
      expect(look.((5 * most * 3) + 1)).to eq([4, 2, 5])
      expect(look.(61)).to eq([1, 2, 5])
      expect(look.(16)).to eq([1, 1, 5])
      expect(look.(8)).to eq([1, 1, 3])
      expect(suite.battle_plan(hits, %w[1 2], 8)[:hits].transform_values { |each| each.map { |hit| hit[:at] } }).to eq('1' => [1260, 1390], '2' => [9000])
      expect(suite.battle_plan(hits, %w[1 2], 1)).to include(reds: { '2' => [9000] }, hits: {})
      expect(look.(0)).to eq([1, 1, 0])
      expect(suite.battle_plan(hits, ['2'], 500)[:reds]).to eq('2' => [9000]) # no picture, no red
    end

    it 'floats each hit up its creature by the browser\'s clock, and turns it red no more than once a second' do
      allow(suite).to receive(:rt_clock?).and_return(true)
      at = 1_800_000_000_000
      hits = { '1' => [{ id: '1', n: 0, amount: 118, at: at, red: true }, { id: '1', n: 1, amount: 9, at: at + 130, red: false }] }
      l = drawn([foe('1'), foe('2')], hits: hits)
      steps = l.select { |ly| ly[:text] == '118' && ly[:foreground][:r] == suite::BATTLE_INK[:r] }
      expect(steps.first[:shown_from]).to eq(at)
      expect(steps.last[:shown_until]).to eq(at + suite::BATTLE_HIT_MS)
      expect(steps.each_cons(2).all? { |a, b| a[:shown_until] == b[:shown_from] && b[:y] <= a[:y] }).to be(true)
      pic = pictures(l).first
      expect(steps).to all(satisfy { |ly| ly[:y].between?(pic[:y] - ly[:h], pic[:y] + pic[:h]) })
      expect(steps.first[:font_size]).to be > l.find { |ly| ly[:text] == '9' }[:font_size]
      expect(l.count { |ly| ly[:shown_from] && ly[:kind] == :image }).to eq(1)
      allow(suite).to receive(:rt_clock?).and_return(false)
      expect(drawn([foe('1')], hits: hits).select { |ly| ly.key?(:shown_from) || ly.key?(:shown_until) }).to be_empty
    end

    it 'says it in words when statuses are text, and in SETTINGS\' choice of health' do
      suite.apply_icon_sizes({ icons: 'text' })
      l = drawn([foe('1', statuses: %w[stunned natures_decay])])
      expect(l.none? { |ly| ly[:kind] == :image }).to be(true)
      expect(words(l)).to include('stunned, natures', 'decay').or include('stunned, natures decay')
      { 'numbers' => '450/600', 'percent' => '75%', 'both' => '450/600 75%' }.each { |k, text| expect(suite.battle_hp([450, 600], k)).to eq(text) }
      expect(words(drawn([foe('1')], names: false))).not_to include('niveous giant warg')
    ensure
      suite.apply_icon_sizes({})
    end

    it 'gives hits that land together a moment each, asks for one redraw, and forgets them after' do
      events = Queue.new
      now = 1_800_000_000_000
      allow(suite).to receive(:battle_now) { now }
      3.times { suite.battle_hit(events, { id: 7, amount: 20 }) }
      suite.battle_hit(events, { id: 8, amount: 5 })
      suite.battle_hit(events, { id: 8, amount: 0 })
      expect(events.size).to eq(1)
      up = suite.battle_hits_now
      expect(up['7'].map { |hit| hit[:at] - now }).to eq([0, 130, 260])
      expect(up['8'].map { |hit| hit[:amount] }).to eq([5])
      suite.battle_hit(events, { id: 8, amount: 5 })
      expect(events.size).to eq(2)
      now += suite::BATTLE_HIT_MS + 261
      expect(suite.battle_hits_now).to be_empty
    end

    it 'turns a creature red once a second at most, though the page is drawn again as its hits go' do
      allow(suite).to receive(:rt_clock?).and_return(true)
      now = 0
      allow(suite).to receive(:battle_now) { 1_900_000_000_000 + now }
      red = Hash.new { |all, id| all[id] = [] }
      [[0, 'a'], [850, 'a'], [900, 'b'], [1500, 'a'], [1860, 'a'], [2350, 'a'], [2500, 'a'], [9000, 'a']].each do |ms, id|
        now = ms
        suite.battle_hit(Queue.new, { id: id, amount: 20 })
        up = suite.battle_hits_now
        expect(up[id].last).to include(at: 1_900_000_000_000 + ms, amount: 20) # each has its number
        up.each { |key, hits| red[key] |= suite.battle_flashes(hits).map { |at| at - 1_900_000_000_000 } }
      end
      expect(red).to eq('a' => [0, 1500, 2500, 9000], 'b' => [900])
      expect(suite.instance_variable_get(:@battle_reds).keys).to eq(['a']) # none kept for long
      now = 20_000
      12.times { suite.battle_hit(Queue.new, { id: 'c', amount: 1 }) } # landing together: 130 ms apart
      expect(suite.battle_flashes(suite.battle_hits_now['c']).map { |at| at - 1_900_000_020_000 }).to eq([0, 1040])
    end

    it 'hears the combat tracker only while it shows' do
      tracker = class_double('Lich::Gemstone::Combat::Tracker', on: 'x', off: nil, enabled?: false, enable!: nil).as_stubbed_const
      was = suite.model
      suite.model = { l6: { rects: {} } }
      suite.battle_tick(Queue.new)
      expect(tracker).not_to have_received(:on)
      suite.model = { l6: shown }
      2.times { suite.battle_tick(Queue.new) }
      expect(tracker).to have_received(:on).with(:damage, name: suite::BATTLE_HEARS).once
      expect(tracker).to have_received(:enable!).once
      suite.model = { l6: { rects: {} } }
      suite.battle_tick(Queue.new)
      expect(tracker).to have_received(:off).with(suite::BATTLE_HEARS).once
    ensure
      suite.model = was
    end

    it 'keeps everyone in the place they came to, the target and the dead too' do
      allow(suite).to receive(:creature_record).and_return(nil)
      go = ->(list) { suite.battle_state(shown, { list: list, names: 'full' })[:list].map { |cr| cr[:id] } }
      plain = ->(id, more = {}) { foe(id, more).except(:art, :grow) }
      expect(go.([plain.('1'), plain.('2'), plain.('3')])).to eq(%w[1 2 3])
      expect(go.([plain.('3', target: true), plain.('4'), plain.('2'), plain.('1', dead: true)])).to eq(%w[1 2 3 4])
      suite.settings['battle-dead'] = false
      expect(go.([plain.('3'), plain.('4'), plain.('1', dead: true)])).to eq(%w[3 4])
      expect(suite.battle_state(shown, { list: [plain.('3')], names: 'noun' })[:list].first).to include(name: 'warg', art: 'niveous_giant_warg')
    ensure
      suite.settings['battle-dead'] = true
    end

    it 'starts the places over in another room' do
      room = 1
      stub_const('Lode::XMLData', double.tap { |d| allow(d).to receive(:room_count) { room } })
      go = ->(ids) { suite.battle_order(ids.map { |id| { id: id } }).map { |cr| cr[:id] } }
      go.(%w[1 2 3])
      expect(go.(%w[3 2 1])).to eq(%w[1 2 3])
      room = 2
      expect(go.(%w[3 2 1])).to eq(%w[3 2 1])
    end

    it 'takes its room from the foot of the story, and gives it back' do
      was = suite.settings.slice('design', 'l6')
      suite.settings['design'] = 'l6'
      suite.settings['l6'] = { 'story' => [10, 50, 700, 500, true] }
      suite.l6_save('battle', on: true)
      rects, = suite.l6_layout
      expect(rects.values_at('story', 'battle')).to eq([[10, 50, 700, 300], [10, 350, 700, 200]])
      suite.l6_save('battle', on: false)
      expect(suite.l6_layout[0]['story']).to eq([10, 50, 700, 500])
      suite.l6_save('battle', on: true)
      expect(suite.l6_layout[0].values_at('story', 'battle')).to eq([[10, 50, 700, 300], [10, 350, 700, 200]])
      suite.l6_save('battle', [900, 0, 400, 200]) # moved away: the story is left as it is
      suite.l6_save('battle', on: false)
      expect(suite.l6_layout[0]['story']).to eq([10, 50, 700, 300])
      suite.l6_save('battle', on: true)
      expect(suite.l6_layout[0].values_at('story', 'battle')).to eq([[10, 50, 700, 300], [900, 0, 400, 200]])
      suite.settings['l6'] = { 'story' => [10, 50, 700, 150, true] } # too low to share
      suite.l6_save('battle', on: true)
      expect(suite.l6_layout[0]['story']).to eq([10, 50, 700, 150])
    ensure
      %w[design l6].each { |k| was.key?(k) ? suite.settings[k] = was[k] : suite.settings.delete(k) }
    end

    it 'has a test with every picture there is, that sends nothing' do
      now = 1_800_000_000_000
      allow(suite).to receive(:battle_now) { now }
      allow(suite::BattleArt).to receive(:all).and_return((1..7).to_h { |i| ["kind_#{i}", ["kind_#{i}.png", 10, 10]] })
      suite.dialog_handle([:dialog, :battle_test, true])
      st = suite.battle_state(shown, {})
      expect(st[:list].map { |cr| cr[:art] }).to eq(%w[kind_1 kind_2 kind_3 kind_4 kind_5])
      l = suite.l6_part_layers('battle', { battle: st }, src, 900, 200)
      expect(l.any? { |ly| ly[:activates] }).to be(false)
      now += 7000
      expect(suite.battle_state(shown, {})[:list][1]).to include(dead: true, hp: [0, 600])
      now += 2000
      expect(suite.battle_state(shown, {})[:list].map { |cr| cr[:art] }).to eq(%w[kind_6 kind_7])
      now += 8000
      expect(suite.battle_test?).to be(false)
    end

    it 'reads as words and buttons on the simple page, without the flying numbers' do
      bt = { list: [foe('1', target: true, statuses: ['stunned']), foe('2')], hits: { '1' => [{ id: '1', n: 0, amount: 777, at: 1_800_000_000_000 }] }, names: true, health: 'numbers' }
      items = suite.simple_read('battle', { battle: bt }, src)
      expect(items.count { |it| it[0] == :button }).to eq(2)
      expect(items.flatten.join(' ')).to include('your target: niveous giant warg', 'stunned', '450/600').and(satisfy { |t| !t.include?('777') })
    end

    describe 'with the dead in the heading' do
      def heading(layers) = layers.select { |ly| ly[:y].to_i < suite.title_px - 1 && ly[:text] }.map { |ly| ly[:text] }

      it 'gives them no place, counts them by noun, and loots one of a noun with a click' do
        l = drawn([foe('1'), foe('2', dead: true, hp: nil), foe('3', dead: true, hp: nil), foe('4', dead: true, hp: nil, name: 'gigas shield-maiden', full: 'brawny gigas shield-maiden', noun: 'shield-maiden')], dead: true)
        expect(pictures(l).size).to eq(1)
        expect(heading(l)).to eq(['BATTLE', 'warg x2', 'shield-maiden x1'])
        expect(l.find { |ly| ly[:src].to_s.include?('status/') && ly[:y].zero? }).not_to be_nil # the skull before them
        expect(l.find { |ly| ly[:key] == 'loot_2' }).to include(activates: true, label: 'warg x2 dead: loot niveous giant warg')
        expect(l.find { |ly| ly[:key] == 'loot_4' }).to include(label: 'shield-maiden x1 dead: loot brawny gigas shield-maiden')
        expect(l.map { |ly| ly[:key] }.compact).not_to include('loot_3')
        expect(words(l)).not_to include('dead', 'No creatures')
      end

      it 'says DEAD in words as text only, and goes by the last word of a name that has no noun' do
        allow(suite).to receive(:text_mode?).and_return(true)
        l = drawn([foe('2', dead: true, hp: nil, noun: nil, name: 'giant warg')], dead: true)
        expect(heading(l)).to eq(['BATTLE', 'DEAD', 'warg x1'])
      end

      it 'leaves them out with the switch off, and says nothing of creatures while only the dead lie there' do
        expect(heading(drawn([foe('1'), foe('2', dead: true)], dead: false))).to eq(['BATTLE'])
        expect(words(drawn([foe('2', dead: true)], dead: true))).not_to include('No creatures')
        expect(words(drawn([foe('2', dead: true)], dead: false))).to include('No creatures')
      end

      it 'counts the nouns it has no room for, and stays clear of the download button' do
        nouns = %w[warg troll ogre golem wight ghoul orc kobold sprite wraith]
        dead = nouns.each_with_index.map { |noun, i| foe((i + 1).to_s, dead: true, noun: noun) }
        l = drawn(dead, dead: true, w: 300, art: { none: true })
        chip = l.find { |ly| ly[:key] == 'battle_art' }
        said = l.select { |ly| ly[:y].to_i < suite.title_px - 1 && ly[:text].to_s.match?(/ x\d|\A\+\d/) }
        expect(said.map { |ly| ly[:x] + ly[:w] }.max).to be <= chip[:x1]
        expect(said.last[:text]).to match(/\A\+\d+\z/)
        shown = said.count { |ly| ly[:text].include?(' x') }
        expect(said.last[:text]).to eq("+#{nouns.size - shown}")
        expect(l.find { |ly| ly[:key] == 'battle_dead_more' }[:label]).to start_with("+#{nouns.size - shown} more dead: #{nouns[shown]} x1")
        expect(drawn(dead, dead: true, w: 60).select { |ly| ly[:kind] != :region }).to all(satisfy { |ly| ly[:x] + ly[:w] <= 60 })
      end

      it 'does not send a loot from its test' do
        l = drawn([foe('t1', dead: true)], dead: true, test: true)
        expect(l.find { |ly| ly[:key] == 'battle_t1' }).to include(activates: false)
      end
    end

    describe 'with the dead where they stood' do
      def heading(layers) = layers.select { |ly| ly[:y].to_i < suite.title_px - 1 && ly[:text] }.map { |ly| ly[:text] }
      def corpse(id, more = {}) = foe(id, { dead: true, hp: nil, statuses: ['dead'], target: true }.merge(more))

      around do |example|
        was = suite.settings.slice('battle-dead', 'battle-formation')
        example.run
      ensure
        suite.settings.merge!('battle-dead' => was['battle-dead'], 'battle-formation' => was['battle-formation'])
      end

      it 'leaves them in their place greyed out, with LOOT and SKIN over them, the word under them, and a click that loots' do
        l = drawn([foe('1'), corpse('2')], dead: 'greyed')
        alive, gone = pictures(l)
        expect([alive[:opacity], gone[:opacity]]).to eq([1.0, suite::BATTLE_DEAD_FADE])
        expect(gone[:x]).to be > alive[:x] # in the place it had
        expect(heading(l)).to eq(['BATTLE']) # greyed alone: the heading does not count them
        own = l.select { |ly| ly[:x].to_i >= 300 && ly[:kind] != :region }
        expect(own.filter_map { |ly| ly[:text] }).to eq(['dead', 'niveous giant warg'])
        expect(own.select { |ly| ly[:text] }.map { |ly| ly[:foreground] }.uniq).to eq([suite::CAPTION]) # the name no longer gold, though it was your target
        expect(own.count { |ly| ly[:kind] == :marker }).to eq(0) # and no target ring
        expect(own.select { |ly| ly[:kind] == :rectangle && [suite.hp_color(1.0), suite.hp_color(0.0)].include?(ly[:color]) }).to be_empty # no health bar
        expect(own.count { |ly| ly[:kind] == :image && ly[:src].to_s.include?('status/') }).to eq(0) # no mark of the dead over it:
        pair = own.select { |ly| ly[:kind] == :image && ly[:src].to_s.include?('hotbar/') }
        expect(pair.map { |ly| ly[:src][%r{hotbar/(\w+)\.png}, 1] }).to eq(%w[loot skin]) # the hotbar's own pictures, side by side
        expect(pair.map { |ly| ly[:y] }.uniq.size).to eq(1)
        expect(pair[1][:x]).to be > pair[0][:x]
        expect(pair.map { |ly| ly[:y] + ly[:h] }.max).to be <= gone[:y] # over its head
        place = l.find { |ly| ly[:key] == 'dead_2' }
        expect(place).to include(kind: :region, activates: true, label: 'dead: loot niveous giant warg')
        skin = l.find { |ly| ly[:key] == 'skin_2' }
        expect(skin).to include(kind: :region, activates: true, label: 'skin niveous giant warg', x1: pair[1][:x], y1: pair[1][:y])
        expect(l.index(skin)).to be > l.index(place) # over the place's own region: a click on the knife skins
        expect(l.map { |ly| ly[:key] }.compact).to contain_exactly('tgt_1', 'dead_2', 'skin_2')
        allow(suite::HotArt).to receive(:url).and_return(nil) # without those pictures: the mark of the dead, as it was
        bare = drawn([foe('1'), corpse('2')], dead: 'greyed')
        expect(bare.count { |ly| ly[:x].to_i >= 300 && ly[:kind] == :image && ly[:src].to_s.include?('status/') }).to eq(1)
        expect(bare.map { |ly| ly[:key] }.compact).to contain_exactly('tgt_1', 'dead_2')
        allow(suite::HotArt).to receive(:url).and_call_original
        plain = drawn([foe('1'), corpse('2', target: false)], dead: 'greyed')
        expect(l).to eq(plain) # nothing of it says it was your target
        up = drawn([foe('1'), corpse('2', target: false, statuses: %w[dead flying])], dead: 'greyed')
        expect(pictures(up).last.values_at(:y, :h)).to eq(gone.values_at(:y, :h)) # and one that flew lies on the floor
      end

      it 'does both when both are asked: greyed out there, and counted in the heading, each with a key of its own' do
        l = drawn([foe('1'), corpse('2'), corpse('3')], dead: 'both')
        expect(pictures(l).map { |ly| ly[:opacity] }).to eq([1.0, suite::BATTLE_DEAD_FADE, suite::BATTLE_DEAD_FADE])
        expect(heading(l)).to eq(['BATTLE', 'warg x2'])
        keys = l.map { |ly| ly[:key] }.compact
        expect(keys).to contain_exactly('tgt_1', 'dead_2', 'dead_3', 'loot_2', 'skin_2', 'skin_3')
      end

      it 'is as it was where they are counted, and shows nothing of them where that is asked' do
        [true, nil, 'count'].each do |way|
          l = drawn([foe('1'), corpse('2')], dead: way)
          expect([pictures(l).size, heading(l)]).to eq([1, ['BATTLE', 'warg x1']]), way.inspect
        end
        [false, 'off'].each do |way|
          l = drawn([foe('1'), corpse('2')], dead: way)
          expect([pictures(l).size, heading(l)]).to eq([1, ['BATTLE']]), way.inspect
        end
        expect(words(drawn([corpse('2')], dead: 'greyed'))).not_to include('No creatures') # it is there
        expect(words(drawn([corpse('2')], dead: 'off'))).to include('No creatures')
      end

      it 'says dead under it in words too, and not among its statuses' do
        allow(suite).to receive(:text_mode?).and_return(true)
        says = words(drawn([corpse('2', statuses: %w[dead prone])], dead: 'greyed'))
        expect(says).to include('dead', 'niveous giant warg')
        expect(says.grep(/prone/)).to be_empty
      end

      it 'lets the dead go first where the part has no room for everyone' do
        list = [corpse('d1'), corpse('d2')] + Array.new(30) { |i| foe(i.to_s) }
        l = drawn(list, dead: 'greyed', w: 400)
        keys = l.map { |ly| ly[:key] }.compact
        shown = keys.count { |k| k.start_with?('tgt_') }
        expect(shown).to be < 30
        expect(keys.grep(/\Adead_/)).to be_empty
        expect(words(l)).to include("+#{32 - shown} more")
        few = drawn([corpse('d1'), foe('1'), foe('2')], dead: 'greyed', w: 600).map { |ly| ly[:key] }.compact
        expect(few).to eq(%w[dead_d1 skin_d1 tgt_1 tgt_2]) # with room they keep the order they came in
        expect(suite.battle_drawn([foe('1'), corpse('2'), foe('3', relic: true)], 1).map { |cr| cr[:id] }).to eq(['3']) # a phylactery before all
        expect(suite.battle_drawn([corpse('2'), foe('1'), foe('3')], 2).map { |cr| cr[:id] }).to eq(%w[1 3])
      end

      it 'keeps a crowd with its dead under what a page holds, and inside the part' do
        list = Array.new(60) { |i| i % 3 == 0 ? corpse(i.to_s) : foe(i.to_s, statuses: %w[stunned], badges: ['bolt.stun'], badge_lich: ['stun']) }
        [[600, 200], [1400, 320], [160, 110]].each do |w, h|
          l = drawn(list, dead: 'both', w: w, h: h)
          expect(l.size).to be <= suite::LAYER_LIMIT
          expect(l.reject { |ly| ly[:kind] == :region }.all? { |ly| ly[:x] >= 0 && ly[:y] >= 0 && ly[:x] + ly[:w].to_i <= w + 1 }).to be(true), "#{w}x#{h}"
          expect(l.map { |ly| ly[:key] }.compact.tally.values.max).to eq(1)
        end
      end

      it 'loots the one that was clicked' do
        sent = []
        allow(suite).to receive(:put) { |line| sent << line }
        suite.handle_region('dead_4711')
        suite.handle_region('loot_12')
        suite.handle_region('skin_4711')
        expect(sent).to eq(['loot #4711', 'loot #12', 'skin #4711'])
      end

      it 'reads the choice from its setting, and an earlier LODE\'s switch as counted or not shown' do
        allow(suite).to receive(:creature_record).and_return(nil)
        plain = ->(id, more = {}) { foe(id, more).except(:art, :grow) }
        seen = lambda do |value|
          suite.settings['battle-dead'] = value
          state = suite.battle_state(shown, { list: [plain.('1'), plain.('2', dead: true)], names: 'full' })
          [suite.battle_dead_show, state[:dead], state[:list].map { |cr| cr[:id] }]
        end
        expect(seen.('count')).to eq(['count', 'count', %w[1 2]])
        expect(seen.('greyed')).to eq(['greyed', 'greyed', %w[1 2]])
        expect(seen.('both')).to eq(['both', 'both', %w[1 2]])
        expect(seen.('off')).to eq(['off', false, %w[1]])
        expect(seen.(true)).to eq(['count', 'count', %w[1 2]])
        expect(seen.(false)).to eq(['off', false, %w[1]])
        expect(seen.(nil)).to eq(['count', 'count', %w[1 2]])
        expect(seen.('buried')).to eq(['count', 'count', %w[1 2]])
        expect(suite::DEFAULT_SETTINGS['battle-dead']).to eq('count')
        suite.dialog_handle([:dialog, :battle_set, 'battle-dead', 'greyed'])
        expect(suite.settings['battle-dead']).to eq('greyed')
        suite.dialog_handle([:dialog, :battle_set, 'battle-dead', true]) # (what the switch sent)
        expect(suite.settings['battle-dead']).to eq('greyed')
      end

      it 'turns the switch an earlier LODE saved into the choice, once, when the settings are read' do
        was = suite.instance_variable_get(:@settings)
        read = lambda do |saved|
          stub_const('Lode::CharSettings', { settings: saved })
          suite.instance_variable_set(:@settings, nil)
          suite.settings['battle-dead']
        end
        expect(read.({ 'battle-dead' => true })).to eq('count')
        expect(read.({ 'battle-dead' => false })).to eq('off')
        expect(read.({ 'battle-dead' => 'both' })).to eq('both')
        # ... and from a file it exported
        file = ->(v) { suite.transfer_clean('prefs', 'battle-dead' => v) }
        expect([true, false, 'both', 'sideways', 3].map { |v| file.(v)['battle-dead'] }).to eq(['count', 'off', 'both', nil, nil])
        expect(read.({})).to eq('count')
      ensure
        suite.instance_variable_set(:@settings, was)
      end

      it 'keeps a dead one\'s place in the fixed formation while it stands there, and frees it where it does not' do
        suite.instance_variable_set(:@battle_slots, nil)
        slots = ->(list, **how) { suite.battle_slots(list, **how).to_h { |cr| [cr[:id], cr[:slot]] } }
        expect(slots.([foe('a'), foe('b'), foe('c')])).to eq('a' => 0, 'b' => 1, 'c' => 2)
        expect(slots.([foe('a', dead: true), foe('b'), foe('c')], dead: true)).to eq('a' => 0, 'b' => 1, 'c' => 2)
        expect(slots.([foe('a', dead: true), foe('b'), foe('c'), foe('d')], dead: true)).to eq('a' => 0, 'b' => 1, 'c' => 2, 'd' => 3)
        expect(slots.([foe('a', dead: true), foe('b'), foe('c'), foe('e')])).to eq('a' => nil, 'b' => 1, 'c' => 2, 'e' => 0)
        allow(suite).to receive(:creature_record).and_return(nil)
        suite.settings.merge!('battle-formation' => 'fixed', 'battle-dead' => 'both')
        suite.instance_variable_set(:@battle_slots, nil)
        state = suite.battle_state(shown, { list: [foe('a', dead: true).except(:art, :grow), foe('b').except(:art, :grow)], names: 'full' })
        expect(state[:list].map { |cr| cr[:slot] }).to eq([0, 1])
        suite.settings['battle-dead'] = 'count'
        suite.instance_variable_set(:@battle_slots, nil)
        state = suite.battle_state(shown, { list: [foe('a', dead: true).except(:art, :grow), foe('b').except(:art, :grow)], names: 'full' })
        expect(state[:list].map { |cr| cr[:slot] }).to eq([nil, 0])
      ensure
        suite.instance_variable_set(:@battle_slots, nil)
      end

      it 'is four choices in a menu of its own and in SETTINGS, and goes back to counted with the part' do
        press = lambda do |key|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          menu = tree.each.find { |c| c.props[:key] == 'battle-dead-menu' }
          btn = menu.each.find { |c| c.props[:key] == key }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [menu.props[:label], btn.props[:indicator].to_s, btn.props[:checked], btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
        end
        suite.settings['battle-dead'] = 'count'
        expect(press.('battle-dead-count')).to eq(['Dead creatures', 'radio', true, 'Counted in the heading', %w[battle-dead count]])
        expect(press.('battle-dead-greyed')).to eq(['Dead creatures', 'radio', false, 'Greyed out where they stand', %w[battle-dead greyed]])
        expect(press.('battle-dead-both')).to eq(['Dead creatures', 'radio', false, 'Greyed out, and counted in the heading', %w[battle-dead both]])
        expect(press.('battle-dead-off')).to eq(['Dead creatures', 'radio', false, 'Not shown', %w[battle-dead off]])
        suite.settings['battle-dead'] = false # an earlier LODE's switch, off
        expect(%w[count greyed both off].map { |k| press.("battle-dead-#{k}")[2] }).to eq([false, false, false, true])
        suite.settings['battle-dead'] = 'both'
        expect(%w[count greyed both off].map { |k| press.("battle-dead-#{k}")[2] }).to eq([false, false, true, false])
        field = suite.dialog_settings_fields.find { |f| f[:key] == 'battle-dead' }
        expect(field).to include(type: :select)
        expect(field[:options].map { |o| o[:value] }).to eq(%w[count greyed both off])
        allow(suite).to receive(:msg)
        suite.part_reset('battle')
        expect(suite.settings['battle-dead']).to eq('count')
      end
    end

    describe 'with the health inside the bar' do
      def bar_of(layers, frac) = layers.find { |ly| ly[:kind] == :rectangle && ly[:color] == suite.hp_color(frac) }
      def inside(layers, bar) = layers.select { |ly| ly[:kind] == :label && ly[:y] == bar[:y] && ly[:h] == bar[:h] }

      it 'writes the numbers in it, dark on the fill and light past it, and saves the row they had' do
        l = drawn([foe('1', hp: [300, 600])])
        bar = bar_of(l, 0.5)
        expect(bar[:h]).to eq(suite.battle_bar_h)
        says = inside(l, bar)
        expect(says.map { |ly| ly[:text] }.join).to eq('300/600')
        expect(says.map { |ly| ly[:foreground] }).to eq([suite::DARK, suite::VALUE])
        expect(says.first[:x]).to be >= bar[:x]
        expect(says.last[:x] + says.last[:w]).to be <= l.find { |ly| ly[:kind] == :rectangle && ly[:y] == bar[:y] && ly[:color] == suite.track }.then { |t| t[:x] + t[:w] + 2 }
        expect(bar[:x] + bar[:w]).to be_within(0.6).of(says.last[:x]) # the fill ends between two letters
        name = l.find { |ly| ly[:text] == 'niveous giant warg' }
        expect(name[:y]).to eq(bar[:y] + bar[:h] + 1)
        expect(suite.battle_under_h({})).to be < 6 + (suite.row_px * 2) + 6
      end

      it 'is all dark when full, all light when empty, and has no bar for a creature whose health is not known' do
        expect(inside(drawn([foe('1', hp: [600, 600])]), bar_of(drawn([foe('1', hp: [600, 600])]), 1.0)).map { |ly| ly[:foreground] }).to eq([suite::DARK])
        l = drawn([foe('1', hp: [0, 600])])
        expect(bar_of(l, 0.0)).to be_nil
        expect(l.find { |ly| ly[:text] == '0/600' }).to include(foreground: suite::VALUE)
        expect(drawn([foe('1', hp: nil)]).count { |ly| ly[:kind] == :rectangle && ly[:h] == suite.battle_bar_h }).to eq(0)
      end

      it 'makes numbers too long for a narrow bar smaller, then says the percent alone, then nothing' do
        many = ->(n) { (1..n).map { |i| foe(i.to_s) } }
        wide = drawn(many.(2), health: 'both')
        expect(words(wide)).to include('450/600 ').or include('450/600 75%').or include('450/600')
        expect(wide.select { |ly| ly[:text].to_s.match?(/\d/) }.map { |ly| ly[:font_size] }.uniq).to eq([suite::BODY_SIZE])
        narrow = drawn(many.(9), health: 'both', w: 600)
        texts = narrow.select { |ly| ly[:kind] == :label && ly[:text].to_s.match?(/\d/) }
        expect(texts.map { |ly| ly[:font_size] }.max).to be < suite::BODY_SIZE
        tight = drawn(many.(9), health: 'both', w: 420)
        expect(words(tight).join).to include('75%')
        expect(words(tight).join).not_to include('450')
        expect(words(drawn(many.(1), w: 30, h: 60)).join).not_to match(/\d/)
      end
    end

    describe 'with your doll at one side' do
      let(:fx) do
        [{ name: 'Stunned', icon: 'bolt.debuff', color: :debuff, ring: 5, time: '0:05', tip: 'Stunned: 5 seconds left' },
         { name: 'Kneeling', icon: 'kneel.posture', color: :posture, time: '', tip: 'Kneeling' },
         *(1..9).map { |i| { name: "Ward #{i}", icon: 'shield.buff', color: :buff, time: ' ', clock: { start_ms: 1000, end_ms: 90_000 }, tip: "Ward #{i}: ends at 1:00:00 PM" } }]
      end
      let(:me) { spec.busy_model.then { |m| m.merge(suite: m[:suite].merge(effects: fx), wounds: { 'rightArm' => [2, 0] }) } }

      def doll(side = 'left', more = {}) = { side: side, debuffs: true, buffs: true, bars: false, hurt: true }.merge(more)
      def stage(list, w: 700, h: 300, **more) = suite.l6_part_layers('battle', me.merge(battle: { list: list, hits: {}, names: true, health: 'numbers' }.merge(more)), src, w, h)
      def figure(layers) = layers.find { |ly| ly[:kind] == :image && !ly[:tint] && !ly[:src].include?('/creatures') && ly[:h] > 60 }
      def rings(layers, key) = layers.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?("#{key}_") }

      it 'fades your picture while you are dead, as a dead creature\'s is, and not otherwise' do
        alive = figure(stage([foe('1')], doll: doll))
        expect(alive[:opacity] || 1.0).to eq(1.0)
        dead = me.merge(suite: me[:suite].merge(effects: fx + [{ name: 'Dead', icon: 'skull.dead', color: :dead, time: '', tip: 'Dead' }]))
        l = suite.l6_part_layers('battle', dead.merge(battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', doll: doll }), src, 700, 300)
        expect(figure(l)).to include(x: alive[:x], y: alive[:y], w: alive[:w], h: alive[:h], opacity: suite::BATTLE_DEAD_FADE)
        expect(rings(l, 'rightArm').size + l.count { |ly| ly[:key].to_s == 'rightArm' }).to be >= 1 # its areas are clicked as before
      end

      it 'stands it at the left from the heading down: your statuses and debuffs at its left, your buffs at its right, the creatures beside the column' do
        l = stage([foe('1'), foe('2')], doll: doll)
        body = figure(l)
        middle = body[:x] + (body[:w] / 2)
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        expect(pictures(l).map { |ly| ly[:x] }.min).to be > line[:x]
        expect(l.select { |ly| ly[:key].to_s.start_with?('tgt_') }.map { |ly| ly[:x1] }.min).to be > line[:x]
        bad = rings(l, 'bfd')
        good = rings(l, 'bfb')
        expect(rings(l, 'bfs')).to be_empty # no row of their own over the doll: its head is right under the heading
        expect(bad.map { |ly| ly[:label] }).to eq(['Kneeling', 'Stunned: 5 seconds left']) # your statuses first
        expect(body[:y]).to be <= suite.title_px + 6
        expect(bad.map { |ly| ly[:x2] }.max).to be < middle - 40
        expect(good.map { |ly| ly[:x1] }.min).to be > middle + 40
        expect(good.map { |ly| ly[:x1] }.min - bad.map { |ly| ly[:x2] }.max).to be_between(94, 100) # the doll between them
        expect([*bad, *good].map { |ly| ly[:y1] }.min).to eq(suite.title_px)
        expect(good.map { |ly| [ly[:x2] - ly[:x1], ly[:y2] - ly[:y1]] }.uniq).to eq([[suite::BATTLE_FX + 4] * 2])
        expect(good.map { |ly| ly[:x1] }.uniq.size).to eq(1) # one column, as the debuffs have: the rest are a number
        expect(good[1][:x1]).to eq(good[0][:x1])
        expect(good.each_cons(2).map { |a, b| b[:y1] - a[:y2] }.min).to be >= 0 # down the doll's side, none over another
        expect(good.size).to eq(7)
        expect(good.map { |ly| ly[:y2] }.max).to be <= body[:y] + body[:h] + 2
        expect(good.last).to include(key: 'bfb_more')
        expect(good.map { |ly| ly[:y2] }.max).to be <= 300
        expect(good.map { |ly| ly[:x2] }.max).to be <= line[:x]
        expect(good.first[:label]).to eq('Ward 1: ends at 1:00:00 PM')
        expect(l.count { |ly| ly[:sweep] }).to eq(good.count { |ly| ly[:key] != 'bfb_more' }) # each buff's ring runs down by the browser's clock
        expect(l.find { |ly| ly[:key] == 'rightArm' }).to include(label: 'tend right arm', activates: true)
        expect(l.find { |ly| ly[:key] == 'rightArm' }[:x2]).to be <= line[:x]
      end

      it 'stands it at the right as well, and leaves it out with the setting off, on the simple page, and where two creatures would not fit beside it' do
        l = stage([foe('1')], doll: doll('right'))
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        expect(figure(l)[:x]).to be > line[:x]
        expect(rings(l, 'bfb').map { |ly| ly[:x2] }.max).to be <= 700
        expect(rings(l, 'bfd').map { |ly| ly[:x1] }.min).to be > line[:x] # at its left there too
        expect(pictures(l).map { |ly| ly[:x] + ly[:w] }.max).to be < line[:x]
        expect(figure(stage([foe('1')]))).to be_nil
        expect(figure(stage([foe('1')], doll: doll, whole: true))).to be_nil
        expect(figure(stage([foe('1')], doll: doll, w: 240))).to be_nil
        expect(figure(stage([foe('1')], doll: doll, w: 280))).not_to be_nil
      end

      it 'turns the creatures to face it, whatever way they are set to face' do
        allow(suite::BattleArt).to receive(:url) { |_, art, left: false| "/data/#{left ? 'creatures_left' : 'creatures'}/#{art}.png" }
        shown = ->(more) { stage([foe('1')], **more).find { |ly| ly[:src].to_s.include?('niveous') }[:src] }
        expect(shown.(doll: doll('left'), face: 'right')).to include('creatures_left/')
        expect(shown.(doll: doll('right'), face: 'left')).to include('creatures/')
        expect(shown.(face: 'left')).to include('creatures_left/')
        expect(shown.(face: 'right')).to include('creatures/')
        expect(shown.(doll: doll('right'), face: 'left', w: 240)).to include('creatures_left/') # no room for the doll: as set
      end

      it 'shows the eyes, BACK and NERVES on it only where you are hurt, unless they are always wanted' do
        marks = ->(layers) { [layers.count { |ly| ly[:src] == src[:eye] }, words(layers) & %w[BACK NERVES]] }
        expect(marks.(stage([foe('1')], doll: doll))).to eq([0, []])
        expect(marks.(stage([foe('1')], doll: doll('left', hurt: false)))).to eq([2, %w[BACK NERVES]])
        hurt = me.merge(wounds: { 'leftEye' => [0, 1], 'nsys' => [2, 0] })
        l = suite.l6_part_layers('battle', hurt.merge(battle: { list: [foe('1')], hits: {}, doll: doll }), src, 700, 300)
        expect(marks.(l)).to eq([1, %w[NERVES]])
      end

      it 'puts your bars under it as plain bars with the words inside, when that is asked, and along the bottom when the doll does not show' do
        l = stage([foe('1')], doll: doll('left', bars: true), bars: 100, h: 420)
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        body = figure(l)
        mine = l.select { |ly| ly[:key].to_s.start_with?('mine_') }
        expect(mine.size).to eq(7)
        expect(mine.map { |ly| ly[:x2] }.max).to be <= line[:x]
        expect(mine.map { |ly| ly[:y1] }.min).to be >= body[:y] + body[:h] - 1
        expect(mine.map { |ly| ly[:y2] - ly[:y1] }.uniq).to eq([13])
        expect(words(l).join(' ')).to include('HEALTH').and include('150/300')
        expect(rings(l, 'bfb').map { |ly| ly[:y2] }.max).to be <= mine.map { |ly| ly[:y1] }.min # under the doll and what stands beside it
        expect(stage([foe('1')], doll: doll('left', bars: true), bars: 100, bars_off: %i[mind stance], h: 420).count { |ly| ly[:key].to_s.start_with?('mine_') }).to eq(5)
        low = stage([foe('1')], doll: doll('left', bars: true), bars: 100, w: 240, h: 420) # too narrow for the doll
        expect(figure(low)).to be_nil
        expect(low.select { |ly| ly[:key].to_s.start_with?('mine_') }.map { |ly| ly[:y1] }.min).to be > 300
        along = stage([foe('1')], doll: doll, bars: 100, h: 420)
        expect(along.select { |ly| ly[:key].to_s.start_with?('mine_') }.map { |ly| ly[:y1] }.min).to be > 300
        expect(stage([foe('1')], doll: doll('left', bars: true), h: 420).count { |ly| ly[:key].to_s.start_with?('mine_') }).to eq(0) # the bars are off
      end

      it 'keeps a row over the doll for your statuses where that is asked, whether or not you have one' do
        plan = ->(h, more = {}) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', more) }, me, 700, h, src) } }
        expect(plan.(500, status: true)).to include(zoom: 1.0, status: suite::BATTLE_STATUS)
        expect(plan.(500, status: true, size: 300)[:status]).to eq(suite::BATTLE_STATUS_PX[1])
        with = stage([foe('1')], doll: doll('left', status: true), h: 500)
        without = stage([foe('1')], doll: doll('left'), h: 500)
        expect(figure(with)[:y] - figure(without)[:y]).to eq(suite::BATTLE_STATUS + 4)
        over = rings(with, 'bfs')
        expect(over).not_to be_empty
        expect(over.map { |ly| ly[:y2] }.max).to be <= figure(with)[:y]
        expect(rings(with, 'bfd').size).to eq(rings(without, 'bfd').size - over.size) # (off, they head the debuffs)
        expect(rings(without, 'bfs')).to be_empty
        calm = suite.l6_part_layers('battle', me.merge(suite: me[:suite].merge(effects: []), battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', doll: doll('left', status: true) }), src, 700, 500)
        expect(figure(calm)[:y]).to eq(figure(with)[:y]) # the room is kept: nothing moves as a status comes and goes
        # Too low for the size asked, the doll is smaller and the row stays; it goes only with the debuffs.
        low = plan.(150, status: true)
        expect(low[:zoom]).to be < 1.0
        expect(low[:status]).to be_positive
        expect(suite::DEFAULT_SETTINGS['battle-doll-status']).to be(true)
        expect(suite::PART_SWITCHES['battle']).to include('battle-doll-status' => 'true')
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('battle-doll-status')
        expect(suite::BATTLE_KEYS).to include('battle-doll-status')
      end

      it 'puts your group under the doll where that is asked and the column has the room, else along the top' do
        expect(suite::BATTLE_GROUP_ALIGNS).to include('doll')
        group = [{ name: 'Ally', hp: [50, 100], group: true }, { name: 'Tester', hp: [80, 100], group: true }, { name: 'Someone', hp: [10, 100], group: true }]
        bt = { group: group, people: { group: true, hurt: false, align: 'doll' } }
        tall = suite.battle_member_h(false)
        draw = ->(foot, h, look = bt) { [].tap { |l| @drawn = suite.battle_group_under(l, spec.art, look, [600, 200], foot, h) } }
        names = ->(l) { l.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('grp_') } }
        l = draw.call(300, 300 + 4 + (tall * 3))
        expect(@drawn).to include(group: nil) # no room's players asked for: nothing is left for the top
        # ... but for somebody hiding, who is told whoever the row is for
        hider = { name: 'Someone is hiding', group: false, unseen: true }
        draw.call(300, 900, bt.merge(group: group + [hider]))
        expect(@drawn[:group]).to eq([hider])
        expect(names.call(l).map { |r| r[:key] }).to eq(%w[grp_u0 grp_u1 grp_u2])
        expect(names.call(l).map { |r| r[:x1] }.uniq.size).to eq(1) # one under the other
        expect(names.call(l)).to all(satisfy { |r| r[:x1] >= 600 && r[:x2] <= 800 && r[:y1] >= 300 })
        two = draw.call(300, 300 + 4 + (tall * 2))
        expect(names.call(two).map { |r| r[:key] }).to eq(%w[grp_u0 grp_umore])
        expect(draw.call(300, 300 + tall)).to be_empty # no room for one: they keep the top
        expect(@drawn).to be_nil
        expect(draw.call(300, 900, bt.merge(people: bt[:people].merge(align: 'center')))).to be_empty
        expect(suite.battle_group_under([], spec.art, bt, nil, nil, 900)).to be_nil # no doll
        # The room's other players are never moved: they keep the top.
        others = [{ name: 'Somebody', group: false }, { name: 'Another', group: false }]
        room = bt.merge(group: [others[0], group[0], others[1]], people: bt[:people].merge(room: true))
        under = draw.call(300, 900, room)
        expect(names.call(under).map { |r| r[:label] }.join).to include('Ally').and(satisfy { |s| !s.include?('Somebody') })
        expect(@drawn[:group]).to eq(others)
        expect(draw.call(300, 900, room.merge(group: others))).to be_empty # none of your group: nothing under the doll
        expect(@drawn).to be_nil
      end

      it 'gives the toolbar a third row while arranging in a narrow window, so HIDDEN is never cut off' do
        base = spec.fresh_model
        m = base.merge(l6: (base[:l6] || {}).merge(arrange: true, hidden: %w[map rt]))
        chips = ->(l) { l.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('l6_', 'pf_', 'dlg_') } }
        wide, _, wide_rows = suite.l6_toolbar(m, spec.art, 2000)
        expect(wide_rows).to eq(1)
        tools = chips.call(wide).select { |ly| %w[l6_arrange l6_menu].include?(ly[:key]) }
        least = (tools.map { |ly| ly[:x2] }.max - tools.map { |ly| ly[:x1] }.min).ceil + 12 # the tools by themselves
        seen = (least..2000).step(10).map do |cw|
          l, tall, rows = suite.l6_toolbar(m, spec.art, cw)
          expect(tall).to eq(suite::TOOLBAR_H * rows), cw.to_s
          expect(chips.call(l).map { |ly| ly[:key] }).to include(*chips.call(wide).map { |ly| ly[:key] }.grep(/\Al6_/)), cw.to_s
          expect(chips.call(l).map { |ly| ly[:x2] }.max).to be <= cw, cw.to_s
          expect(chips.call(l).find { |ly| ly[:key] == 'l6_menu' }[:y1]).to be >= suite::TOOLBAR_H * 2 if rows == 3
          rows
        end
        expect(seen.uniq.sort).to eq([1, 2, 3])
      end

      it 'gives a toolbar on the board its second row where nothing lies, so the filters show there and not only under MENUS' do
        base = spec.fresh_model
        row = suite.l6_bar_h(1)
        draw = lambda do |under, foot: 1600, w: 826, more: {}|
          rects = { 'story' => [0, 0, 826, 500], 'quick' => [0, 517, 826, 50], 'prompt' => [0, under, 826, 40], 'battle' => [900, 0, 300, foot] }
          m = base.merge(l6: (base[:l6] || {}).merge({ rects: rects, bar: [0, 567, w, row] }, more))
          layers, _, rows = suite.l6_toolbar(m, spec.art, (w / suite.l6_bar_zoom).floor)
          chips = layers.select { |ly| ly[:kind] == :region }
          expect(chips.map { |ly| ly[:x2] }.max).to be <= w / suite.l6_bar_zoom
          expect(suite.l6_bar_rows(m, w)).to eq(rows) # (the board is as tall as what is drawn)
          [rows, chips.map { |ly| ly[:key] }.grep(/\Apf_/).sort, chips]
        end
        filters = %w[pf_animals pf_combat pf_flare pf_spam]
        rows, keys, chips = draw.(567 + (row * 2))
        expect([rows, keys]).to eq([2, filters])
        expect(chips.select { |ly| filters.include?(ly[:key]) }.map { |ly| ly[:y1] }.min).to be >= suite::TOOLBAR_H
        # a part there, or the end of the board: one row, as before, and nothing is covered or made taller
        expect(draw.(567 + row).first(2)).to eq([1, []])
        expect(draw.(400, foot: 567 + row).first(2)).to eq([1, []])
        # across the top the board starts under one row; wide enough, all of it is on one anyway
        expect(draw.(567 + (row * 2), more: { bar: nil }).first(2)).to eq([1, []])
        expect(draw.(567 + (row * 2), w: 1500).first(2)).to eq([1, filters])
      end

      it 'writes the time left under each status, debuff and buff beside the doll, with a switch, and makes the room for it' do
        %w[DEFAULT_SETTINGS BATTLE_KEYS].each { |c| expect(suite.const_get(c)).to include('battle-doll-times') }
        expect(suite::PART_SWITCHES['battle']).to include('battle-doll-times' => 'true')
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('battle-doll-times')
        expect(suite.battle_fx_per(1.0, 13)).to be < suite.battle_fx_per(1.0)
        fx = [{ icon: 'x', name: 'Calm', tip: 'Calm', time: '45s', clock: { start_ms: 0, end_ms: 45_000 } }, { icon: 'x', name: 'Held', tip: 'Held', time: '' }]
        draw = lambda do |cap|
          [].tap { |l| suite.battle_fx_grid(l, spec.art, fx, 'bfb', { x: 100, y: 10, cols: 1, per: 4, size: 20, step: 26, times: cap }) }
        end
        times = ->(l) { l.select { |ly| ly[:kind] == :label && ly[:countdown] } }
        expect(times.call(draw.call(0))).to be_empty
        shown = times.call(draw.call(13))
        expect(shown.map { |ly| [ly[:text], ly[:countdown]] }).to eq([['45s', { end: 45_000, format: 'compact' }]])
        expect(shown.first[:y]).to be >= 10 + 20
        row = [].tap { |l| suite.battle_statuses(l, spec.art, fx, { x: 0, y: 5, w: 200, mid: 100, size: 24, times: 13 }) }
        expect(times.call(row).map { |ly| ly[:y] }).to eq([29])
      end

      it 'makes the doll smaller in a low part, then lets the bars go, then the statuses and debuffs, and the doll last' do
        plan = ->(h, more = {}) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', { bars: true }.merge(more)), bars: 100 }, me, 700, h, src) } }
        tall = plan.(500)
        expect(tall).to include(zoom: 1.0, fx: suite::BATTLE_FX, dcols: 1, bcols: 1, per: 7) # one column at each side
        expect(tall[:status]).to eq(0) # no row over the doll unless it is asked: the statuses head the debuffs' column
        expect(tall[:bars].size).to eq(7)
        less = plan.(270)
        expect(less[:zoom]).to be_between(0.5, 0.95)
        expect([less[:bars].size, less[:dcols], less[:bcols]]).to eq([7, 1, 1])
        low = plan.(170)
        expect(low).to include(bars: nil, dcols: 1, bcols: 1)
        expect(low[:zoom]).to be > less[:zoom] # without the bars the doll has the height
        expect(plan.(90)).to be_nil
        expect(plan.(500, debuffs: false, buffs: false)).to include(dcols: 0, bcols: 0, w: 94 + 4 + (2 * suite.battle_doll_over(me, src))) # the picture's own margins
        expect(plan.(500, buffs: false)).to include(dcols: 1, bcols: 0)
        # (what it holds never depends on how many effects there are)
        expect(suite.in_window('battle') { suite.battle_side_plan({ doll: doll }, me.merge(suite: {}), 700, 300, src) }).to eq(suite.in_window('battle') { suite.battle_side_plan({ doll: doll }, me, 700, 300, src) })
        allow(suite).to receive(:text_mode?).and_return(true) # text only: lines over and under the doll, the buffs first to go
        expect(plan.(500)).to include(zoom: 1.0, buffs: suite::BATTLE_FX_ROWS, dcols: 0, bcols: 0)
        expect(plan.(500)[:debuffs]).to be_positive
        expect(plan.(110)).to include(buffs: 0, bars: nil, debuffs: 0)
        expect(plan.(90)).to be_nil
      end

      describe 'and the damage you take' do
        let(:at) { 1_800_000_000_000 }
        let(:you) { { hits: [{ id: suite::BATTLE_YOU, n: 0, amount: 118, at: at, red: true }, { id: suite::BATTLE_YOU, n: 1, amount: 9, at: at + 130, red: false }], max: 300 } }

        before { allow(suite).to receive(:rt_clock?).and_return(true) }

        it 'rises over the doll as a creature\'s does over it, the doll red for a moment, and stays twice as long' do
          l = stage([foe('1')], doll: doll, you: you, hits: { '1' => [{ id: '1', n: 2, amount: 40, at: at, red: true }] })
          line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
          body = figure(l)
          red_ink = ->(ly) { ly[:foreground].slice(:r, :g, :b) == suite::BATTLE_YOU_INK.slice(:r, :g, :b) }
          steps = l.select { |ly| ly[:text] == '118' && red_ink.(ly) }
          expect(l.count { |ly| ly[:text] == '118' && ly[:foreground].slice(:r, :g, :b) == suite::BATTLE_INK.slice(:r, :g, :b) }).to eq(0) # red: not a creature's yellow
          expect(suite::BATTLE_YOU_INK.values_at(:r, :g, :b)).to satisfy { |r, g, b| r > 200 && g < 100 && b < 100 }
          expect(steps.size).to eq(suite::BATTLE_HIT_STEPS)
          expect(steps.first[:font_size]).to be_between(46, 60) # twice a creature's, whose largest is 30
          expect(steps.first[:shown_from]).to eq(at)
          expect(steps.last[:shown_until]).to eq(at + (suite::BATTLE_HIT_MS * 2))
          expect(steps.each_cons(2).all? { |a, b| a[:shown_until] == b[:shown_from] && b[:y] <= a[:y] }).to be(true)
          expect(steps).to all(satisfy { |ly| ly[:x] + ly[:w] <= line[:x] && ly[:y].between?(body[:y] - ly[:h], body[:y] + body[:h]) })
          expect(steps.first[:font_size]).to be > l.find { |ly| ly[:text] == '9' }[:font_size] # a larger share of your health, a larger number
          hardy = stage([foe('1')], doll: doll, you: you.merge(max: 6000)) # the same blow is less of more health
          expect(hardy.find { |ly| ly[:text] == '118' }[:font_size]).to be < steps.first[:font_size]
          red = l.select { |ly| ly[:kind] == :image && ly[:tint] && ly[:src] == body[:src] }
          expect(red.map { |ly| ly.values_at(:x, :y, :w, :h, :shown_from, :shown_until) }).to eq([[*body.values_at(:x, :y, :w, :h), at, at + suite::BATTLE_FLASH_MS]])
          theirs = l.select { |ly| ly[:text] == '40' && ly[:foreground].slice(:r, :g, :b) == suite::BATTLE_INK.slice(:r, :g, :b) }
          expect(theirs.size).to eq(suite::BATTLE_HIT_STEPS)
          expect(theirs.last[:shown_until]).to eq(at + suite::BATTLE_HIT_MS) # a creature's as before
          expect(theirs.map { |ly| ly[:x] }.min).to be > line[:x]
          expect(stage([foe('1')], doll: doll).count { |ly| ly[:text] == '118' }).to eq(0)
          expect(stage([foe('1')], you: you).count { |ly| ly[:text] == '118' }).to eq(0) # no doll, nothing to draw them over
        end

        it 'is red and twice the size of a creature\'s, and never wider than the column' do
          hit = { id: 'x', n: 0, amount: 40, at: at, red: false }
          plan = { steps: 1, shadows: 0 }
          size = lambda do |box, **how|
            one = []
            suite.battle_hits(one, [hit], box, 20, plan, [0, 300], **how)
            one.first
          end
          theirs = size.([100, 40, 200, 300])
          yours = size.([100, 40, 200, 300], ink: suite::BATTLE_YOU_INK, grow: suite::BATTLE_YOU_GROW)
          expect(suite::BATTLE_YOU_GROW).to eq(2)
          expect(yours[:font_size]).to eq(theirs[:font_size] * 2)
          expect(yours[:foreground]).to eq(suite::BATTLE_YOU_INK.merge(a: 1.0))
          expect(size.([100, 40, 200, 40])[:font_size]).to eq(18) # a creature's on a low picture: as before
          expect(theirs[:foreground]).to eq(suite::BATTLE_INK.merge(a: 1.0))
          expect(size.([100, 40, 200, 90], grow: 2)[:font_size]).to be_between(size.([100, 40, 200, 90])[:font_size] + 1, (90 * 0.32).round) # on a low one, as large as leaves several apart
          # Several at once have a height each, by their turn among your own, and stay apart as they rise.
          [[100, 40, 200, 182], [0, 16, 94, 91], [10, 40, 282, 546]].each do |box|
            three = []
            suite.battle_hits(three, (0..2).map { |n| hit.merge(n: 7, lane: n, amount: 150) }, box, 16, { steps: 4, shadows: 0 }, [0, 300], grow: 2)
            tops = three.each_slice(4).map { |steps| steps.map { |ly| ly[:y] }.minmax }
            glyph = three.first[:font_size] * 0.75
            expect(tops.sort.each_cons(2)).to all(satisfy { |(_, low), (high, _)| high - low >= glyph }), "in #{box.inspect}: #{tops.inspect} for a #{glyph} high number"
            expect(three.map { |ly| ly[:y] + (ly[:font_size] * 1.2) }.max).to be <= box[1] + box[3] + 2 # inside the doll's height
          end
          # In a column too narrow for it at that size, it is as large as fits, inside it.
          big = { id: 'x', n: 1, amount: 1888, at: at, red: false }
          tight = []
          suite.battle_hits(tight, [big], [30, 40, 60, 300], 20, plan, [0, 300], grow: 2, within: [10, 100])
          free = []
          suite.battle_hits(free, [big], [30, 40, 60, 300], 20, plan, [0, 300], grow: 2)
          expect(tight.first[:font_size]).to be < free.first[:font_size]
          expect(tight.first[:font_size]).to be >= 10
          expect(tight.first[:x]).to be >= 10
          expect(tight.first[:x] + tight.first[:w]).to be <= 110
          # Over the doll: inside its column at either side, whatever the doll's size.
          %w[left right].each do |side|
            [50, 100, 200].each do |pct|
              hard = you.merge(hits: [{ id: suite::BATTLE_YOU, n: 0, amount: 299, at: at, red: true }, { id: suite::BATTLE_YOU, n: 1, amount: 1234, at: at, red: false },
                                      { id: suite::BATTLE_YOU, n: 2, amount: 7, at: at, red: false }])
              l = stage([foe('1')], doll: doll(side, size: pct), you: hard, w: 900, h: 500)
              line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
              nums = l.select { |ly| %w[299 1234 7].include?(ly[:text]) }
              expect(nums).not_to be_empty
              expect(nums).to all(satisfy { |ly| side == 'left' ? ly[:x] >= 0 && ly[:x] + ly[:w] <= line[:x] + 1 : ly[:x] >= line[:x] && ly[:x] + ly[:w] <= 900 })
            end
          end
        end

        it 'draws only the newest few, in no more layers than it may take, and as plain numbers where the browser has no clock' do
          many = { hits: (0...9).map { |n| { id: suite::BATTLE_YOU, n: n, amount: 10 + n, at: at + (130 * n), red: n.zero? } }, max: 300 }
          l = stage([foe('1')], doll: doll, you: many)
          plain = stage([foe('1')], doll: doll)
          expect(l.size - plain.size).to be <= suite::BATTLE_YOU_LAYERS
          expect(l.filter_map { |ly| ly[:text] } & (10..18).map(&:to_s)).to eq(%w[15 16 17 18])
          allow(suite).to receive(:rt_clock?).and_return(false)
          still = stage([foe('1')], doll: doll, you: you)
          expect(still.select { |ly| ly[:text] == '118' }).not_to be_empty
          expect(still.select { |ly| %w[118 9].include?(ly[:text]) }.none? { |ly| ly.key?(:shown_from) || ly.key?(:shown_until) }).to be(true)
          expect(still.count { |ly| ly[:kind] == :image && ly[:tint] && ly[:src] == figure(still)[:src] }).to eq(0)
        end

        it 'is your health falling: as much as it fell, while the part shows and the numbers are wanted' do
          class_double('Lich::Gemstone::Combat::Tracker', on: 'x', off: nil, enabled?: true, enable!: nil).as_stubbed_const
          hp = 300
          stub_const('Char', double(max_health: 300).tap { |c| allow(c).to receive(:health) { hp } })
          was = suite.model
          %i[@battle_you_hp @battle_you_hits].each { |iv| suite.instance_variable_set(iv, nil) }
          suite.battle_hits_now
          events = Queue.new
          suite.model = { l6: shown }
          suite.battle_tick(events) # the first look: nothing to fall from
          # Without the doll there is nothing to draw them over: nothing is kept, and the page is not asked to draw.
          hp = 290
          suite.battle_tick(events)
          expect([suite.battle_you_hits_now, events.size]).to eq([[], 0])
          allow(suite).to receive(:simple?).and_return(true)
          suite.settings['battle-doll'] = 'right'
          hp = 280
          suite.battle_tick(events)
          expect([suite.battle_you_hits_now, events.size]).to eq([[], 0]) # nor on the simple page, which has no doll
          allow(suite).to receive(:simple?).and_call_original
          hp = 300
          suite.battle_tick(events)
          hp = 262
          suite.battle_tick(events)
          hp = 270 # healed: no hit
          suite.battle_tick(events)
          hits = suite.battle_you_hits_now
          expect(hits.map { |hit| hit.values_at(:id, :amount, :red) }).to eq([[suite::BATTLE_YOU, 38, true]])
          expect(hits[0][:lane]).to be_between(0, 2)
          expect(events.size).to eq(1)
          expect(events.pop).to eq([:battle])
          suite.settings['battle-doll-hits'] = false
          hp = 200
          suite.battle_tick(events)
          suite.settings['battle-doll-hits'] = true
          suite.model = { l6: { rects: {} } } # the part is not there
          hp = 150
          suite.battle_tick(events)
          suite.model = { l6: shown }
          suite.battle_tick(events) # back: it falls from where it is now
          expect(suite.battle_you_hits_now.size).to eq(1)
          hp = 120
          suite.battle_tick(events)
          expect(suite.battle_you_hits_now.map { |hit| hit[:amount] }).to eq([38, 30])
          landed = hits[0][:at]
          allow(suite).to receive(:battle_now).and_return(landed + suite::BATTLE_HIT_MS + 10)
          expect(suite.battle_you_hits_now.size).to eq(2) # up when a creature's would be gone
          allow(suite).to receive(:battle_now).and_return(landed + (suite::BATTLE_HIT_MS * 2))
          expect(suite.battle_you_hits_now.map { |hit| hit[:amount] }).to eq([30])
        ensure
          suite.model = was
          suite.settings.delete('battle-doll-hits')
          %i[@battle_you_hp @battle_you_hits @battle_heard].each { |iv| suite.instance_variable_set(iv, nil) }
        end

        it 'goes to the part with your doll, and is a switch of the doll\'s' do
          stub_const('Char', double(name: 'Tester', health: 280, max_health: 300))
          allow(suite).to receive_messages(save_settings: nil, group_nouns: [])
          allow(suite::BattleArt).to receive(:face_left)
          was = %w[battle-doll battle-doll-hits].to_h { |k| [k, suite.settings[k]] }
          suite.instance_variable_set(:@battle_you_hits, [{ id: suite::BATTLE_YOU, n: 1, amount: 20, at: suite.battle_now, red: true }])
          suite.settings.merge!('battle-doll' => 'left', 'battle-doll-hits' => true)
          expect(suite.battle_state(shown, { list: [] })[:you]).to include(max: 300, hits: [include(amount: 20)])
          suite.dialog_handle([:dialog, :battle_set, 'battle-doll-hits', false])
          expect(suite.settings['battle-doll-hits']).to be(false)
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:you)
          suite.settings.merge!('battle-doll' => 'off', 'battle-doll-hits' => true)
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:you)
          suite.settings['battle-doll'] = 'left'
          suite.instance_variable_set(:@battle_you_hits, [])
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:you) # none up: the part is as without them
          suite.battle_test_set(true) # the test shows two of its own each round
          start = suite.instance_variable_get(:@battle_test)
          allow(suite).to receive(:battle_now).and_return(start + 1300)
          expect(suite.battle_state(shown, { list: [] })[:you]).to include(max: 300, hits: [include(id: suite::BATTLE_YOU, amount: 18, at: start + 1200)])
        ensure
          suite.battle_test_set(false)
          suite.settings.merge!(was)
          suite.instance_variable_set(:@battle_you_hits, nil)
        end
      end

      it 'keeps the doll in the middle of its column, whatever stands beside it' do
        mid = lambda do |l|
          body = figure(l)
          line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
          [body[:x] + (body[:w] / 2.0), line[:x] / 2.0]
        end
        [{}, { buffs: false }, { debuffs: false }, { debuffs: false, buffs: false }, { size: 175 }, { bars: true }].each do |more|
          at, middle = mid.(stage([foe('1')], doll: doll('left', more), bars: 100, w: 900, h: 600))
          expect(at).to be_within(1).of(middle), more.inspect
        end
        l = stage([foe('1')], doll: doll('right'), w: 900, h: 600) # at the right as well
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        body = figure(l)
        expect(body[:x] + (body[:w] / 2.0)).to be_within(1).of((line[:x] + 900) / 2.0)
        # (as many columns at its left as at its right; the debuffs are in the one next to it while they fit there)
        many = (1..9).map { |i| { name: "Curse #{i}", icon: 'skull.debuff', color: :debuff, time: ' ', tip: "Curse #{i}" } }
        with = ->(list) { suite.l6_part_layers('battle', me.merge(suite: me[:suite].merge(effects: list), battle: { list: [foe('1')], hits: {}, doll: doll }), src, 900, 600) }
        few = rings(with.(many.first(3)), 'bfd')
        expect([few.size, few.map { |ly| ly[:x1] }.uniq.size, few.map { |ly| ly[:y1] }.uniq.size]).to eq([3, 1, 3]) # one under the other
        l = with.(many) # more than the column holds: the rest are a number (the next column out is only for a column wider than the doll needs)
        expect(rings(l, 'bfd').map { |ly| ly[:x1] }.uniq.size).to eq(1)
        expect(rings(l, 'bfd').last[:label]).to start_with('+3 more')
        expect(rings(l, 'bfd').map { |ly| ly[:x2] }.max).to be < mid.(l)[1] - 47 # all of them at the doll's left
      end

      it 'draws the whole picture at either side with nothing beside the doll, and its areas where they are drawn' do
        plain = []
        body = suite.figure_layers(plain, me, src, nerves_top: true, hurt_only: true)
        own = plain.find { |ly| ly[:kind] == :image && ly[:h] > 60 }
        over = suite.battle_doll_over(me, src)
        expect(over).to be >= [-own[:x], own[:x] + own[:w] - 94].max # the picture is wider than the doll it holds
        expect(over).to be_between(1, 40)
        every = []
        suite.figure_layers(every, me.merge(wounds: suite::BODY.keys.to_h { |area| [area, [3, 3]] }), src, nerves_top: true)
        expect(every.map { |ly| ly[:x] }.min).to be >= -over # whatever you are hurt by
        expect(every.map { |ly| ly[:x] + ly[:w] }.max).to be <= 94 + over
        [[false, false], [true, false], [false, true], [true, true]].each do |bad, good|
          %w[left right].each do |side|
            [50, 100, 150, 175, 300].each do |size|
              [[1000, 500], [700, 300], [1400, 900]].each do |w, h|
                l = stage([foe('1')], doll: doll(side, debuffs: bad, buffs: good, size: size), w: w, h: h)
                pic = figure(l)
                zoom = pic[:h] / own[:h].to_f
                expect(pic[:w]).to be_within(1).of(own[:w] * zoom), "#{side} #{size}% in #{w}x#{h}: the picture is #{pic[:w]} wide, not #{(own[:w] * zoom).round}"
                expect(pic[:x]).to be >= 0
                expect(pic[:x] + pic[:w]).to be <= w
                head = l.find { |ly| ly[:kind] == :region && ly[:key] == 'head' }
                expect((head[:x1] + head[:x2]) / 2.0 - pic[:x]).to be_within(1.5).of((body['head'][1] - own[:x]) * zoom), "#{side} #{size}% in #{w}x#{h}: the head is clicked beside the head"
              end
            end
          end
        end
        # Whichever side the picture reaches further past the doll.
        [[-30, 100, 30], [0, 130, 36], [10, 60, 0]].each do |x, wide, reach|
          suite.instance_variable_set(:@battle_doll_over, nil)
          allow(suite).to receive(:figure_layers) { |l, *| l << { kind: :image, x: x, y: 0, w: wide, h: 100 } }
          expect(suite.battle_doll_over(me, src)).to eq(reach)
        end
        allow(suite).to receive(:figure_layers).and_call_original
        suite.instance_variable_set(:@battle_doll_over, nil)
        # Text only, the column has the picture's margins too.
        allow(suite).to receive(:text_mode?).and_return(true)
        words = suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', size: 300) }, me, 1400, 900, src) }
        expect(words[:w]).to eq(((94 + (2 * suite.battle_doll_over(me, src))) * words[:zoom]).ceil + 4)
        allow(suite).to receive(:text_mode?).and_call_original
        # The doll's middle is the column's, at either side.
        at_left = stage([foe('1')], doll: doll('left', debuffs: false, buffs: false, size: 150), w: 1000, h: 500)
        line = at_left.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        expect(figure(at_left)[:x] + (figure(at_left)[:w] / 2.0)).to be_within(1.5).of(line[:x] / 2.0)
      end

      it 'sizes your statuses and your effects with the doll: larger beside a larger one, smaller beside a smaller' do
        plan = ->(size) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', size: size) }, me, 1400, 900, src) } }
        expect(plan.(100)[:fx]).to eq(20)
        expect(plan.(200)[:fx]).to eq(40)
        expect(plan.(300)[:fx]).to eq(suite::BATTLE_FX_PX[1]) # the most they get
        expect(plan.(50)[:fx]).to eq(suite::BATTLE_FX_PX[0]) # and the least
        expect([100, 125, 150, 200].map { |size| plan.(size)[:per] }).to eq([7, 7, 7, 7]) # as many down the doll's side at any size from its own up
        l = stage([foe('1')], doll: doll('left', size: 200), w: 1400, h: 900)
        expect(rings(l, 'bfb').map { |ly| ly[:x2] - ly[:x1] }.uniq).to eq([44])
        expect(rings(l, 'bfd').map { |ly| ly[:y2] - ly[:y1] }.uniq).to eq([44]) # your statuses as large as the rest
        pic = l.find { |ly| ly[:kind] == :image && ly[:w] == 40 && ly[:h] == 40 }
        expect(pic).not_to be_nil # an effect's picture at that size
      end

      it 'draws the doll at the size asked for, larger or smaller, and no larger than the part has room for' do
        plan = ->(size, w: 900, h: 700, **more) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', { size: size }.merge(more)) }, me, w, h, src) } }
        expect(plan.(100)).to include(zoom: 1.0, w: 94 + 4 + (2 * (suite::BATTLE_FX + 6)))
        expect(plan.(nil)[:zoom]).to eq(1.0)
        expect(plan.(50)).to include(zoom: 0.5, w: suite::BATTLE_SIDE_W)
        big = plan.(200)
        expect(big).to include(zoom: 2.0, w: (94 * 2) + 4 + (2 * ((suite::BATTLE_FX * 2) + 6)))
        expect(plan.(900)[:zoom]).to eq(3.0) # no more than the most there is
        expect(plan.(200, h: 300)[:zoom]).to be_within(0.02).of((300 - suite.title_px - 2) / 170.0) # too low for that: what fits under the heading
        expect(plan.(300, w: 500, h: 900)[:w]).to be <= 250 # the creatures keep half the part
        expect(plan.(300, w: 300, h: 900)[:w]).to be <= 300 - 1 - ((suite::BATTLE_SLOT * 2) + 8) # and two places
        l = stage([foe('1')], doll: doll('left', size: 200), w: 900, h: 700)
        body = figure(l)
        usual = figure(stage([foe('1')], doll: doll, w: 900, h: 700))
        expect(body[:h]).to be_within(2).of(usual[:h] * 2)
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        expect(line[:x]).to eq(big[:w])
        expect(pictures(l).map { |ly| ly[:x] }.min).to be > line[:x]
        arm = l.find { |ly| ly[:key] == 'rightArm' }
        expect(arm[:x2] - arm[:x1]).to eq(24) # its areas grow with it
        expect(suite.battle_doll_drawn).to eq(100) # (the last one drawn)
      end

      it 'fills the part where that is asked: as large as there is room for, whatever its size, until a step gives it a size again' do
        was = %w[battle-doll battle-doll-size battle-doll-fill].to_h { |k| [k, suite.settings[k]] }
        allow(suite).to receive(:save_settings)
        plan = ->(h, more = {}) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', more) }, me, 1400, h, src) } }
        expect(plan.(800, size: 100)[:zoom]).to eq(1.0)
        full = plan.(800, size: 100, fill: true)
        expect(full[:zoom]).to be > 2.5
        expect(plan.(1600, size: 100, fill: true)[:zoom]).to eq(suite::BATTLE_DOLL_SIZE[1] / 100.0) # never past the largest size there is
        expect(plan.(300, size: 100, fill: true)[:zoom]).to be_between(1.0, 2.0) # a lower part: what it has room for
        narrow = suite.in_window('battle') { suite.battle_side_plan({ doll: doll('left', fill: true) }, me, 500, 800, src) }
        expect(narrow[:w]).to be <= 250 # the creatures keep half the part
        expect(suite::DEFAULT_SETTINGS['battle-doll-fill']).to be(false)
        expect(suite::PART_SWITCHES['battle']).to include('battle-doll-fill' => 'false')
        expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('battle-doll-fill')
        suite.settings.merge!('battle-doll' => 'left', 'battle-doll-size' => 100, 'battle-doll-fill' => false)
        expect(suite.battle_state(shown, { list: [] })[:doll]).not_to have_key(:fill)
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll-fill', true])
        expect(suite.battle_state(shown, { list: [] })[:doll]).to include(fill: true, size: 100)
        suite.instance_variable_set(:@battle_doll_drawn, 212)
        items = lambda do
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, Queue.new, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          %w[battle-doll-fill battle-doll-up battle-doll-down].map { |key| tree.each.find { |c| c.props[:key] == key }.props.values_at(:label, :checked, :disabled) }
        end
        expect(items.call).to eq([['As large as BATTLE has room for', true, false], ['Larger (now 212%: it fills BATTLE)', false, true], ['Smaller', false, false]])
        suite.dialog_handle([:dialog, :battle_doll_step, -1]) # from the size that is seen
        expect(suite.settings.values_at('battle-doll-fill', 'battle-doll-size')).to eq([false, 200])
        expect(items.call.first).to eq(['As large as BATTLE has room for', false, false])
      ensure
        suite.settings.merge!(was)
        suite.instance_variable_set(:@battle_doll_drawn, nil)
      end

      it 'is made larger and smaller from the menu, on whole steps, and Smaller starts from the size that is seen' do
        was = %w[battle-doll battle-doll-size].to_h { |k| [k, suite.settings[k]] }
        allow(suite).to receive(:save_settings)
        suite.settings.merge!('battle-doll' => 'left', 'battle-doll-size' => 100)
        expect(suite.battle_state(shown, { list: [] })[:doll]).to include(size: 100)
        suite.instance_variable_set(:@battle_doll_drawn, 100)
        suite.dialog_handle([:dialog, :battle_doll_step, 1])
        expect(suite.settings['battle-doll-size']).to eq(125)
        suite.settings['battle-doll-size'] = 290
        suite.dialog_handle([:dialog, :battle_doll_step, 1])
        suite.dialog_handle([:dialog, :battle_doll_step, 1])
        expect(suite.settings['battle-doll-size']).to eq(300)
        suite.instance_variable_set(:@battle_doll_drawn, 61) # a low part: it is asked at 300 and seen at 61
        suite.dialog_handle([:dialog, :battle_doll_step, -1])
        expect(suite.settings['battle-doll-size']).to eq(50)
        suite.dialog_handle([:dialog, :battle_doll_step, -1])
        expect(suite.settings['battle-doll-size']).to eq(50)
        suite.settings['battle-doll-size'] = 4000
        expect(suite.battle_doll_size).to eq(300)
      ensure
        suite.settings.merge!(was)
        suite.instance_variable_set(:@battle_doll_drawn, nil)
      end

      it 'says in the menu what size it is, and when the part has no room for a larger one' do
        was = %w[battle-doll battle-doll-size].to_h { |k| [k, suite.settings[k]] }
        allow(suite::BattleArt).to receive(:face_left)
        pair = lambda do |drawn|
          suite.instance_variable_set(:@battle_doll_drawn, drawn)
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          %w[battle-doll-up battle-doll-down].map do |key|
            btn = tree.each.find { |c| c.props[:key] == key }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [btn.props[:label], btn.props[:disabled] == true, events.pop(true)]
          end
        end
        suite.settings.merge!('battle-doll' => 'left', 'battle-doll-size' => 150)
        expect(pair.(150)).to eq([['Larger (now 150%)', false, [:dialog, :battle_doll_step, 1]], ['Smaller', false, [:dialog, :battle_doll_step, -1]]])
        expect(pair.(61).map { |one| one.first(2) }).to eq([['Larger (now 61%: BATTLE has no room for more)', true], ['Smaller', false]])
        expect(pair.(45).map { |one| one[1] }).to eq([true, true])
        suite.settings['battle-doll-size'] = 300
        expect(pair.(300).map { |one| one[1] }).to eq([true, false])
        suite.settings['battle-doll-size'] = 50
        expect(pair.(50).map { |one| one[1] }).to eq([false, true])
        suite.settings['battle-doll'] = 'off'
        expect(pair.(61).map { |one| one.first(2) }).to eq([['Larger (now 50%)', true], ['Smaller', true]]) # no doll: nothing to size
      ensure
        suite.settings.merge!(was)
        suite.instance_variable_set(:@battle_doll_drawn, nil)
      end

      it 'counts the effects it has no place for, names them in the tip, and lists them as text in the text look' do
        l = stage([foe('1')], doll: doll('left', size: 50))
        more = l.find { |ly| ly[:key] == 'bfb_more' }
        shown = rings(l, 'bfb').size - 1
        expect(more[:label]).to start_with("+#{9 - shown} more: Ward #{shown + 1}")
        many = me.merge(suite: me[:suite].merge(effects: fx.first(2) * 6)) # more statuses and debuffs than their column holds
        crowd = rings(suite.l6_part_layers('battle', many.merge(battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', doll: doll }), src, 700, 300), 'bfd')
        expect(crowd.last).to include(key: 'bfd_more')
        expect(crowd.last[:label]).to start_with("+#{12 - (crowd.size - 1)} more: ")
        expect(crowd.first(2).map { |ly| ly[:label] }).to eq(%w[Kneeling Kneeling]) # the statuses are the first to have a place
        allow(suite).to receive(:text_mode?).and_return(true)
        text = stage([foe('1')], doll: doll, w: 900, h: 400)
        expect(words(text)).to include('Stunned', 'Kneeling', 'Ward 1')
        expect(text.count { |ly| ly[:sweep] }).to eq(0)
      end

      it 'keeps every layer inside what a page takes, at any size and text size, with everything on' do
        hits = (1..30).to_h { |i| [i.to_s, Array.new(6) { |n| { id: i.to_s, n: n, amount: 40 + n, at: 1_800_000_000_000 + (n * 100) } }] }
        busy = { statuses: %w[stunned prone webbed rooted flying], badges: Array.new(5, 'bolt.stun'), badge_lich: Array.new(5, 'stun') }
        many = (1..30).map { |i| foe(i.to_s, busy.merge(dead: i > 26)) }
        %w[icons text].each do |mode|
          allow(suite).to receive(:text_mode?).and_return(mode == 'text')
          [[60, 28], [200, 120], [300, 200], [700, 300], [1000, 200], [1900, 900]].each do |w, h|
            [1.0, 3.0].each do |font|
              %w[left right].each do |side|
                l = suite.with_font(font) { stage(many, w: w, h: h, hits: hits, dead: true, doll: doll(side, bars: true, size: side == 'left' ? 100 : 300), bars: 100, hazards: %w[web web cloud], group: [{ name: 'Adventurer', hp: [10, 20], group: true }], people: { group: true }) }
                name = "#{mode} #{w}x#{h} #{font} #{side}"
                expect(l.size).to be <= suite::LAYER_LIMIT, name
                l.each do |ly|
                  if ly[:kind] == :region then expect([ly[:x1], ly[:y1]].min).to be >= 0, "#{name} #{ly}"
                  else expect([ly[:x], ly[:y], ly[:w] - 0.01, ly[:h] - 0.01].min).to be >= 0, "#{name} #{ly}"
                  end
                end
              end
            end
          end
        end
      end

      describe 'the ring under its feet and the lines of what you did' do
        let(:hard) { { clock: true, total: 5, start_ms: 1000, end_ms: 6000 } }
        let(:cast) { { clock: true, total: 3, start_ms: 1000, end_ms: 4000 } }
        let(:did) do
          [{ n: 4, kind: 'as', who: 'warg', text: '118', secs: 3, tip: 'You swing a spiked mace at a giant warg!' },
           { n: 3, kind: 'cs', who: 'ooze', text: 'warded', secs: 3, soft: true, tip: 'You gesture at a sanguine ooze.' },
           { n: 2, kind: 'heal', who: 'Somebody', secs: nil, tip: 'You focus on Somebody.' },
           { n: 1, kind: 'hard', text: '3s', secs: 3, tip: 'You search the warg.' }]
        end

        def ringed(layers, name) = layers.select { |ly| ly[:kind] == :image && ly[:src].to_s.end_with?(name) }
        def said(layers) = layers.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('act_') }

        it 'draws your roundtime as a red ring on the ground, the doll standing in it, and the cast roundtime blue inside it' do
          l = stage([foe('1')], doll: doll('right', ring: true), ring: { hard: hard, cast: cast }, h: 420)
          body = figure(l)
          tracks = ringed(l, suite::RtArt.track_name)
          lit = ringed(l, suite::RtArt.lit_name)
          expect(tracks.map { |ly| ly[:tint] }).to eq([suite::RT_TINT[:hard], suite::RT_TINT[:cast]])
          expect(tracks.map { |ly| l.index(ly) }.max).to be < l.index(body) # under the doll, not over its feet
          outer, inner = tracks
          expect([outer[:w], outer[:h]]).to eq([86, 24]) # nearly the doll's width, flat on the ground
          expect(outer[:y] + outer[:h] - (body[:y] + body[:h])).to be_between(8, 12) # well out in front of the feet
          expect(inner[:w]).to be < outer[:w]
          expect(inner[:x]).to be > outer[:x]
          expect(outer[:x] + (outer[:w] / 2.0)).to be_within(1).of(body[:x] + (body[:w] / 2.0)) # in the middle under it
          expect(outer[:y]).to be < body[:y] + body[:h] # behind the feet...
          expect(outer[:y] + outer[:h]).to be > body[:y] + body[:h] # ...and out in front of them
          sweeps = lit.select { |ly| ly[:sweep] }
          expect(sweeps.map { |ly| [ly[:sweep], ly[:shown_until]] }).to eq([[{ start: 1000, end: 6000 }, 6000], [{ start: 1000, end: 4000 }, 4000]])
          # As one ends, it is whole for a moment: ready.
          expect((lit - sweeps).map { |ly| [ly[:shown_from], ly[:shown_until]] }).to eq([[6000, 6000 + suite::BATTLE_RING_DONE_MS], [4000, 4000 + suite::BATTLE_RING_DONE_MS]])
          counts = l.select { |ly| ly[:countdown] }
          expect(counts.map { |ly| [ly[:text], ly[:countdown], ly[:shown_until], ly[:align]] }).to eq([['5', { end: 6000 }, 6000, :center], ['3', { end: 4000 }, 4000, :center]])
          ends = [outer[:x], outer[:x] + outer[:w]]
          counts.zip(ends) do |ly, x| # on its two ends
            expect(ly[:x] + (ly[:w] / 2.0)).to be_within(1.5).of(x)
            expect(ly[:y] + (ly[:h] / 2.0)).to be_within(1.5).of(outer[:y] + (outer[:h] / 2.0))
          end
          line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
          expect((tracks + counts).map { |ly| ly[:x] }.min).to be > line[:x]
          expect(l.find { |ly| ly[:key] == 'mine_ring' }).to include(label: 'Your roundtime, and your cast roundtime inside it')
        end

        it 'is a faint ring while you have no roundtime, lit by steps where the browser cannot turn it, and gone with its switch' do
          idle = stage([foe('1')], doll: doll('right', ring: true), ring: { hard: { secs: 0, step: 0, total: 5 }, cast: { secs: 0, step: 0, total: 0 } }, h: 420)
          expect(ringed(idle, suite::RtArt.track_name).size).to eq(2)
          expect(ringed(idle, suite::RtArt.lit_name)).to be_empty
          expect(idle.count { |ly| ly[:countdown] }).to eq(0)
          steps = stage([foe('1')], doll: doll('right', ring: true), ring: { hard: { secs: 2, step: 20, total: 5 } }, h: 420) # (cast roundtime off in ROUNDTIME)
          expect(ringed(steps, suite::RtArt.track_name).size).to eq(1)
          expect(ringed(steps, suite::RtArt.dial_name(20)).map { |ly| ly[:tint] }).to eq([suite::RT_TINT[:hard]])
          expect(words(steps)).to include('2')
          off = stage([foe('1')], doll: doll('right'), ring: { hard: hard }, h: 420)
          expect(ringed(off, suite::RtArt.track_name)).to be_empty
          expect(off.find { |ly| ly[:key] == 'mine_ring' }).to be_nil
          # The ring is a picture: text only, your roundtime is in the compact bars.
          allow(suite).to receive(:text_mode?).and_return(true)
          expect(ringed(stage([foe('1')], doll: doll('right', ring: true), ring: { hard: hard }, h: 420), suite::RtArt.track_name)).to be_empty
        end

        it 'lists what you did between the feet and the bars, the newest first and the older ones fainter' do
          l = stage([foe('1')], doll: doll('right', ring: true, acts: 3, bars: true), ring: { hard: hard }, acts: did, bars: 100, h: 460)
          body = figure(l)
          lines = said(l)
          expect(lines.map { |ly| ly[:label] }).to eq(['You swing a spiked mace at a giant warg! - 3 seconds of roundtime', 'You gesture at a sanguine ooze. - 3 seconds of cast roundtime', 'You focus on Somebody.'])
          expect(lines.map { |ly| ly[:y2] - ly[:y1] }.uniq).to eq([suite::ROW - 1])
          expect(lines.map { |ly| ly[:y1] }).to eq(lines.map { |ly| ly[:y1] }.sort)
          expect(lines.first[:y1]).to be >= body[:y] + body[:h]
          bars = l.select { |ly| ly[:key].to_s.start_with?('mine_') && ly[:key] != 'mine_ring' }
          expect(lines.last[:y2]).to be < bars.map { |ly| ly[:y1] }.min
          texts = l.select { |ly| ly[:kind] == :label && ly[:y] >= lines.first[:y1] && ly[:y] <= lines.last[:y1] }
          expect(texts.map { |ly| ly[:text] }).to eq(['AS - warg', ' - 118', 'CS - ooze', ' - warded', 'Heal - Somebody'])
          expect(texts.map { |ly| ly[:foreground][:a] }).to eq([1.0, 1.0, 0.8, 0.8, 0.64])
          expect(texts[1]).to include(emphasis: :strong, foreground: include(suite::BATTLE_INK.slice(:r, :g, :b))) # the damage, as over a creature
          expect(texts[1][:x]).to be > texts[0][:x]
          expect(texts.map { |ly| ly[:foreground].slice(:r, :g, :b) }.values_at(0, 2, 4).uniq.size).to eq(3) # each kind its own color
        end

        it 'shows a named action as its name and its seconds, and an attack that rolled nothing as Atk' do
          list = [{ n: 9, kind: 'hard', name: 'Hide', text: '4s', secs: 4, soft: false, tip: 'You attempt to blend with the surroundings.' },
                  { n: 8, kind: 'atk', who: 'warg', text: 'evade', secs: 1, soft: false, tip: 'You punch at a warg!' },
                  { n: 7, kind: 'hard', name: 'Item', text: '1s / 3s', secs: 1, cast: 3, soft: false, tip: nil }]
          l = stage([foe('1')], doll: doll('right', acts: 3), acts: list, h: 420)
          expect(l.count { |ly| ly[:kind] == :image && ly[:src].to_s =~ /(hard|cast)_rt/ }).to eq(0) # words, not hourglasses
          expect(words(l)).to include('Hide', ' - 4s', 'Atk - warg', ' - evade', 'Item', ' - 1s / 3s')
          expect(said(l).map { |ly| ly[:label] }.first).to eq('You attempt to blend with the surroundings. - 4 seconds of roundtime')
          expect(suite::BATTLE_ACT_INK.keys).to include('atk')
        end

        it 'shows both hourglasses for what gave roundtime and cast roundtime at once: the red with its seconds, then the blue with its own' do
          list = [{ n: 9, kind: 'hard', text: '1s', secs: 1, cast: 3, soft: false, tip: 'You rub your belt.' }]
          l = stage([foe('1')], doll: doll('right', acts: 1), acts: list, h: 420)
          glass = l.select { |ly| ly[:kind] == :image && ly[:src].to_s =~ /(hard|cast)_rt/ }
          expect(glass.map { |ly| ly[:src][/(hard|cast)_rt/] }).to eq(%w[hard_rt cast_rt])
          expect(glass.map { |ly| ly[:y] }.uniq.size).to eq(1) # on one line
          secs = l.select { |ly| ly[:kind] == :label && %w[1s 3s].include?(ly[:text]) }
          expect(secs.map { |ly| ly[:text] }).to eq(%w[1s 3s])
          expect(glass[1][:x]).to be >= secs[0][:x] + suite.text_w('1s', suite::BODY_SIZE, strong: true) # after the red one's seconds
          expect(secs[1][:x]).to be > glass[1][:x]
          expect(said(l).map { |ly| ly[:label] }).to eq(['You rub your belt. - 1 second of roundtime, 3 seconds of cast roundtime'])
          allow(suite).to receive(:text_mode?).and_return(true)
          expect(words(stage([foe('1')], doll: doll('right', acts: 1), acts: list, h: 420))).to include('RT - 1s, Cast - 3s')
        end

        it 'shows anything else that gave roundtime as its hourglass and the seconds, red, or blue for a spell' do
          list = [did.last, { n: 0, kind: 'cast', text: '3s', secs: 3, soft: true, tip: 'You gesture.' }]
          l = stage([foe('1')], doll: doll('right', acts: 2), acts: list, h: 420)
          glass = l.select { |ly| ly[:kind] == :image && ly[:src].to_s =~ /(hard|cast)_rt/ }
          expect(glass.map { |ly| ly[:src][/(hard|cast)_rt/] }).to eq(%w[hard_rt cast_rt])
          expect(glass.map { |ly| [ly[:w], ly[:h]] }.uniq).to eq([[suite::ROW - 1, suite::ROW - 1]])
          expect(glass.map { |ly| ly[:opacity] }).to eq([1.0, 0.8])
          expect(words(l)).to include('3s')
          expect(said(l).map { |ly| ly[:label] }).to eq(['You search the warg. - 3 seconds of roundtime', 'You gesture. - 3 seconds of cast roundtime'])
          allow(suite).to receive(:text_mode?).and_return(true)
          plain = stage([foe('1')], doll: doll('right', acts: 2), acts: list, h: 420)
          expect(words(plain)).to include('RT - 3s', 'Cast - 3s')
          expect(plain.count { |ly| ly[:kind] == :image && ly[:src].to_s =~ /_rt/ }).to eq(0)
        end

        it 'keeps the room of its lines whether or not you have done anything, so the bars stay where they are' do
          bars = ->(l) { l.select { |ly| ly[:key].to_s.start_with?('mine_') && ly[:key] != 'mine_ring' }.map { |ly| ly[:y1] }.min }
          draw = ->(list, lines) { stage([foe('1')], doll: doll('right', acts: lines, bars: true), acts: list, bars: 100, h: 460) }
          none = bars.(draw.([], 0))
          expect(bars.(draw.([], 3))).to eq(none + (3 * suite::ROW) + 1)
          expect(bars.(draw.(did, 3))).to eq(none + (3 * suite::ROW) + 1)
          expect(bars.(draw.(did.first(1), 5))).to eq(none + (5 * suite::ROW) + 1)
          expect(said(draw.(did, 0))).to be_empty
          expect(said(draw.(did, 2)).size).to eq(2) # no more lines than asked for
          expect(said(draw.(did, 5)).size).to eq(4)
          long = draw.([did.first.merge(who: 'shield-maiden of the frozen north +2')], 1)
          shown = long.find { |ly| ly[:text].to_s.start_with?('AS - ') }
          expect(shown[:text]).to end_with('..')
          expect(shown[:x] + suite.text_w(shown[:text], suite::BODY_SIZE) + suite.text_w(' - 118', suite::BODY_SIZE, strong: true)).to be <= long.find { |ly| ly[:key] == 'act_0' }[:x2]
        end

        it 'gives the doll its size where the column has the room, and in a low part lets the lines go before the bars' do
          plan = ->(h, more = {}) { suite.in_window('battle') { suite.battle_side_plan({ doll: doll('right', { bars: true, acts: 3, ring: true }.merge(more)), bars: 100 }, me, 700, h, src) } }
          tall = plan.(560)
          expect(tall).to include(zoom: 1.0, acts: 3)
          expect(tall[:low]).to be_positive
          expect(tall[:ring]).to eq({})
          need = suite.title_px + 2 + 170 + suite.battle_ring_box(1.0)[2] + (3 * suite::ROW) + 1 + tall[:low]
          expect(plan.(need)).to include(zoom: 1.0, acts: 3) # exactly the room: nothing is made smaller for them
          tight = plan.(need - 30)
          expect(tight[:acts]).to eq(3)
          expect(tight[:zoom]).to be < 1.0 # the doll gives first, down to its smallest
          expect(tight[:low]).to be_positive
          low = (200..need).map { |h| plan.(h) }.find { |one| one && one[:acts].zero? && one[:low].positive? }
          expect(low).to include(zoom: be >= suite::BATTLE_DOLL_LEAST) # then the lines go, and the bars stay under the doll
          expect(plan.(560, acts: 0)).to include(acts: 0, zoom: 1.0)
          expect(plan.(560, ring: false)[:ring]).to be_nil
          allow(suite).to receive(:text_mode?).and_return(true)
          words = plan.(560)
          expect(words).to include(acts: 3)
          expect(words[:ring]).to be_nil
        end
      end
    end

    describe 'with the creatures facing left' do
      let(:art) { suite::BattleArt }
      let(:dir) { Dir.mktmpdir('lode_face') }

      # An 8-bit picture with a palette, its pixels the numbers given, row by row.
      def drawing(rows, type: 3, filter: 0)
        chunk = ->(name, data) { [data.bytesize].pack('N') + name + data + [Zlib.crc32(name + data)].pack('N') }
        head = [rows.first.size, rows.size, 8, type, 0, 0, 0].pack('NNC5')
        "\x89PNG\r\n\x1a\n".b + chunk.('IHDR', head) + chunk.('PLTE', ([10, 20, 30] * 8).pack('C*')) + chunk.('tRNS', [0, 255].pack('C*')) +
          chunk.('IDAT', Zlib::Deflate.deflate(rows.map { |row| ([filter] + row).pack('C*') }.join)) + chunk.('IEND', ''.b)
      end

      def pixels(png)
        parts = suite::Pictures.chunks(png)
        width, = parts.assoc('IHDR')[1].unpack('NN')
        Zlib::Inflate.inflate(parts.assoc('IDAT')[1]).bytes.each_slice(width + 1).map { |row| row.drop(1) }
      end

      before do
        stub_const('DATA_DIR', dir)
        allow(art).to receive(:all).and_call_original
        FileUtils.mkdir_p(File.join(dir, 'lode', 'creatures'))
        File.binwrite(File.join(dir, 'lode', 'creatures', 'warg.png'), drawing([[1, 2, 3], [4, 5, 6]]))
        File.binwrite(File.join(dir, 'lode', 'creatures', 'odd.png'), drawing([[1, 2, 3]], type: 2))
        art.forget
      end

      after do
        art.instance_variable_get(:@turning)&.join
        art.forget
        FileUtils.rm_rf(dir)
      end

      it 'mirrors a picture row by row and keeps everything else of it' do
        turned = art.flipped(drawing([[1, 2, 3], [4, 5, 6]]))
        expect(pixels(turned)).to eq([[3, 2, 1], [6, 5, 4]])
        was, now = [drawing([[1, 2, 3], [4, 5, 6]]), turned].map { |png| suite::Pictures.chunks(png) }
        expect(now.map(&:first)).to eq(%w[IHDR PLTE tRNS IDAT IEND])
        expect(now.reject { |name, _| name == 'IDAT' }).to eq(was.reject { |name, _| name == 'IDAT' })
        expect(art.flipped(art.flipped(drawing([[7, 0, 0, 1]])))).to eq(drawing([[7, 0, 0, 1]]))
      end

      it 'leaves alone a picture that is not made like the set: no palette, or filtered rows' do
        expect(art.flipped(drawing([[1, 2, 3]], type: 2))).to be_nil
        expect(art.flipped(drawing([[1, 2, 3]], filter: 1))).to be_nil
      end

      it 'makes the mirrored ones beside the set, once, and names one only when it is there' do
        src = { prefix: '/data/' }
        expect(art.url(src, 'warg', left: true)).to eq('/data/creatures/warg.png') # not made yet: as it is drawn
        art.face_left
        art.instance_variable_get(:@turning).join
        made = File.join(dir, 'lode', 'creatures_left', 'warg.png')
        expect(pixels(File.binread(made))).to eq([[3, 2, 1], [6, 5, 4]])
        expect(File.exist?(File.join(dir, 'lode', 'creatures_left', 'odd.png'))).to be(false)
        expect(Dir.children(File.join(dir, 'lode', 'creatures_left')).sort).to eq(%w[made.txt warg.png]) # nothing half written left behind
        expect(art.left_count).to eq(1)
        expect(art.url(src, 'warg', left: true)).to eq('/data/creatures_left/warg.png')
        expect(art.url(src, 'warg')).to eq('/data/creatures/warg.png')
        expect(art.url(src, 'odd', left: true)).to eq('/data/creatures/odd.png')
        allow(Thread).to receive(:new).and_call_original
        art.face_left # the set is done: nothing to do
        expect(Thread).not_to have_received(:new)
      end

      it 'says what facing left has still to make and how large that is, and nothing once it is made' do
        allow(art).to receive(:left_owed).and_call_original
        bytes = %w[warg odd].sum { |name| File.size(File.join(dir, 'lode', 'creatures', "#{name}.png")) }
        expect(art.left_owed).to eq([2, bytes])
        expect(suite.battle_left_owed).to eq('2 pictures, under 1 MB')
        expect(suite.battle_left_ask).to include('2 pictures, under 1 MB', 'data/lode/creatures_left', 'once', 'deleted')
        expect(suite.battle_left_label('Creatures face left')).to eq('Creatures face left (first draws them facing left: 2 pictures, under 1 MB)')
        allow(File).to receive(:stat).and_call_original
        art.left_owed
        expect(File).not_to have_received(:stat) # counted once for a set
        # While they are being made there is nothing to ask.
        art.instance_variable_set(:@turning, instance_double(Thread, alive?: true, join: nil))
        expect(art.left_owed).to eq([0, 0])
        art.instance_variable_set(:@turning, nil)
        expect(art.left_owed).to eq([2, bytes])
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(art.left_owed).to eq([0, 0])
        expect([suite.battle_left_owed, suite.battle_left_ask]).to eq([nil, nil])
        expect(suite.battle_left_label('Creatures face left')).to eq('Creatures face left')
        # At another start what is there is found: the one that could not be turned is not asked about again.
        art.forget
        art.instance_variable_set(:@turned, nil)
        expect(art.left_owed).to eq([0, 0])
        # A picture that came since is owed, and it alone.
        new = File.join(dir, 'lode', 'creatures', 'troll.png')
        File.binwrite(new, drawing([[1, 2], [3, 4]]))
        File.utime(Time.now + 60, Time.now + 60, new)
        art.forget
        expect(art.left_owed).to eq([1, File.size(new)])
        expect(suite.battle_left_owed).to eq('1 picture, under 1 MB')
        # So is one that was drawn again since its copy was made.
        File.utime(Time.now - 10, Time.now - 10, new)
        art.face_left
        art.instance_variable_get(:@turning).join
        art.forget
        expect(art.left_owed).to eq([0, 0])
        warg = File.join(dir, 'lode', 'creatures', 'warg.png')
        File.utime(Time.now + 120, Time.now + 120, warg)
        art.forget
        expect(art.left_owed).to eq([1, File.size(warg)])
        # With the folder deleted, all of them are.
        FileUtils.rm_rf(File.join(dir, 'lode', 'creatures_left'))
        art.forget
        expect(art.left_owed.first).to eq(3)
      end

      it 'does not ask again in a session that tried and could write nothing' do
        allow(art).to receive(:left_owed).and_call_original
        allow(File).to receive(:binwrite).and_call_original
        allow(File).to receive(:binwrite).with(/creatures_left/, anything).and_raise(Errno::EACCES)
        allow(File).to receive(:write).and_call_original
        allow(File).to receive(:write).with(/creatures_left/, anything).and_raise(Errno::EACCES)
        expect(art.left_owed.first).to eq(2)
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(art.left_count).to eq(0)
        expect(art.left_owed).to eq([0, 0])
      end

      it 'says the size in megabytes, and nothing where there are no pictures' do
        allow(art).to receive(:left_owed).and_return([579, 30_932_992])
        expect(suite.battle_left_owed).to eq('579 pictures, about 29.5 MB')
        allow(art).to receive(:left_owed).and_return([40, 2 * 1_048_576])
        expect(suite.battle_left_owed).to eq('40 pictures, about 2 MB')
        allow(art).to receive(:left_owed).and_call_original
        FileUtils.rm_rf(File.join(dir, 'lode', 'creatures'))
        art.forget
        expect(art.left_owed).to eq([0, 0])
        expect(suite.battle_left_ask).to be_nil
      end

      it 'names no mirrored picture once their folder is deleted, and makes them again' do
        src = { prefix: '/data/' }
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(art.url(src, 'warg', left: true)).to eq('/data/creatures_left/warg.png')
        FileUtils.rm_rf(File.join(dir, 'lode', 'creatures_left'))
        later = Time.now + art::LOOK_SECONDS + 1
        allow(Time).to receive(:now).and_return(later)
        expect(art.url(src, 'warg', left: true)).to eq('/data/creatures/warg.png') # a page that named it would be refused
        expect(art.left_count).to eq(0)
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(art.url(src, 'warg', left: true)).to eq('/data/creatures_left/warg.png')
      end

      it 'mirrors a picture again when a newer one has come, and all of them after the set is forgotten' do
        art.face_left
        art.instance_variable_get(:@turning).join
        made = File.join(dir, 'lode', 'creatures_left', 'warg.png')
        File.binwrite(File.join(dir, 'lode', 'creatures', 'warg.png'), drawing([[9, 8, 7], [6, 5, 4]]))
        File.utime(Time.now + 5, Time.now + 5, File.join(dir, 'lode', 'creatures', 'warg.png'))
        art.forget
        expect(art.left_count).to eq(0)
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(pixels(File.binread(made))).to eq([[7, 8, 9], [4, 5, 6]])
        expect(art.left_count).to eq(1)
      end

      it 'shows a picture as it is drawn when its mirrored one cannot be written' do
        allow(File).to receive(:binwrite).and_call_original
        allow(File).to receive(:binwrite).with(/creatures_left/, anything).and_raise(Errno::EACCES)
        art.face_left
        art.instance_variable_get(:@turning).join
        expect(art.left_count).to eq(0)
        expect(art.url({ prefix: '/data/' }, 'warg', left: true)).to eq('/data/creatures/warg.png')
      end

      it 'asks for them only while the creatures face left, and tells the page how many there are' do
        allow(art).to receive(:face_left)
        allow(art).to receive(:left_count).and_return(3)
        was = %w[battle-face battle-doll].to_h { |k| [k, suite.settings[k]] }
        suite.settings.merge!('battle-face' => 'right', 'battle-doll' => 'off')
        expect(suite.battle_state(shown, { list: [] })).to include(face: 'right').and satisfy { |bt| !bt.key?(:turned) && !bt.key?(:doll) }
        expect(art).not_to have_received(:face_left)
        suite.settings['battle-face'] = 'left'
        expect(suite.battle_state(shown, { list: [] })).to include(face: 'left', turned: 3)
        suite.settings.merge!('battle-face' => 'right', 'battle-doll' => 'left')
        expect(suite.battle_state(shown, { list: [] })).to include(turned: 3, doll: include(side: 'left'))
        suite.settings.merge!('battle-face' => 'sideways', 'battle-doll' => 'right')
        expect(suite.battle_state(shown, { list: [] })).to include(face: 'right').and satisfy { |bt| !bt.key?(:turned) }
        expect(art).to have_received(:face_left).twice
      ensure
        suite.settings.merge!(was)
      end
    end

    describe 'its doll, facing and bars as settings' do
      let(:keys) { %w[battle-doll battle-doll-size battle-doll-debuffs battle-doll-buffs battle-doll-hurt-only battle-doll-hits battle-face battle-bars-place battle-bars doll-hurt-only] }

      around do |example|
        was = keys.to_h { |k| [k, suite.settings[k]] }
        example.run
      ensure
        suite.settings.merge!(was)
      end

      before { allow(suite).to receive_messages(save_settings: nil, msg: nil) }

      it 'has the ring as a switch and the lines as a choice of none to five: in the doll\'s menu, in SETTINGS and among what a reset puts back' do
        was = suite.settings.slice('battle-doll-ring', 'battle-doll-actions')
        press = lambda do |key|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          btn = tree.each.find { |c| c.props[:key] == key }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
        end
        expect(suite::DEFAULT_SETTINGS.values_at('battle-doll-ring', 'battle-doll-actions')).to eq([true, '3'])
        expect(suite::PART_SWITCHES['battle']).to include('battle-doll-ring' => 'true', 'battle-doll-actions' => '3')
        expect(suite::ACT_LINES.keys).to eq(%w[0 1 2 3 4 5])
        suite.settings.merge!('battle-doll' => 'right', 'battle-doll-ring' => true, 'battle-doll-actions' => '3')
        expect(press.('battle-doll-ring')).to eq([true, false, 'Your roundtime as a ring under its feet', ['battle-doll-ring', false]])
        expect(press.('battle-doll-acts-3')).to eq([true, false, 'The last 3', %w[battle-doll-actions 3]])
        expect(press.('battle-doll-acts-0')).to eq([false, false, 'None', %w[battle-doll-actions 0]])
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll-actions', '5'])
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll-actions', '9']) # not one of them
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll-ring', false])
        expect(suite.settings.values_at('battle-doll-ring', 'battle-doll-actions')).to eq([false, '5'])
        state = suite.battle_state(shown, { list: [] })
        expect(state[:doll]).to include(ring: false, acts: 5)
        expect(state).not_to have_key(:ring) # the roundtime is not read for a ring that is off
        expect(state[:acts]).to eq([])
        expect(press.('battle-doll-acts-5')[0]).to be(true)
        suite.settings.merge!('battle-doll-ring' => true, 'battle-doll-actions' => '0')
        state = suite.battle_state(shown, { list: [] })
        expect(state).to include(ring: {})
        expect(state).not_to have_key(:acts)
        suite.settings['battle-doll'] = 'off'
        expect(press.('battle-doll-ring')[1]).to be(true) # nothing to switch without the doll
        page = suite.settings_sections.inspect
        expect(page).to include('key: "battle-doll-ring"', 'key: "battle-doll-actions"', 'The last 3')
      ensure
        %w[battle-doll-ring battle-doll-actions].each { |key| was.key?(key) ? suite.settings[key] = was[key] : suite.settings.delete(key) }
      end

      it 'starts with the doll at the right, where the creatures face it as they are drawn, and the bars along the bottom' do
        expect(suite::DEFAULT_SETTINGS.values_at(*keys)).to eq(['right', 100, true, true, true, true, 'right', 'bottom', false, false])
        suite.settings['battle-doll'] = suite::DEFAULT_SETTINGS['battle-doll']
        allow(suite::BattleArt).to receive(:face_left) { raise 'no picture is made for the doll where it starts' }
        expect(suite.battle_state(shown, { list: [] })).to include(doll: include(side: 'right'), face: 'right')
        expect(suite.battle_state(shown, { list: [] })).not_to have_key(:turned)
      end

      it 'takes each from the right-click menu, and only what is on its list' do
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll', 'left'])
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll-buffs', false])
        suite.dialog_handle([:dialog, :battle_set, 'battle-bars-place', 'doll'])
        suite.dialog_handle([:dialog, :battle_set, 'battle-bars', true])
        expect(suite.battle_state(shown, { list: [] })[:doll]).to eq(side: 'left', debuffs: true, buffs: false, bars: true, compact: false, hurt: true, size: 100, ring: true, acts: 3, status: true, times: true)
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll', 'middle'])
        suite.dialog_handle([:dialog, :battle_set, 'battle-face', 'up'])
        suite.dialog_handle([:dialog, :battle_set, 'battle-bars-place', true])
        expect(suite.settings.values_at('battle-doll', 'battle-face', 'battle-bars-place')).to eq(%w[left right doll])
        suite.dialog_handle([:dialog, :battle_set, 'battle-doll', 'off'])
        expect(suite.battle_state(shown, { list: [] })).not_to have_key(:doll)
      end

      it 'has a menu for the doll, one for the facing, and the place of the bars among the bars' do
        allow(suite::BattleArt).to receive(:face_left)
        press = lambda do |key|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          expect(%w[battle-doll-menu battle-face-menu battle-bars-menu].map { |k| tree.each.find { |c| c.props[:key] == k }.props[:menu].to_s }).to all(eq('submenu'))
          btn = tree.each.find { |c| c.props[:key] == key }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
        end
        suite.settings.merge!('battle-doll' => 'off', 'battle-face' => 'right', 'battle-bars' => true, 'battle-bars-place' => 'bottom')
        expect(press.('battle-doll-off')).to eq([true, false, 'No doll', %w[battle-doll off]])
        expect(press.('battle-doll-left')).to eq([false, false, 'Your doll at the left', %w[battle-doll left]])
        expect(press.('battle-doll-buffs')).to include(true, true) # nothing to switch while there is no doll
        expect(press.('battle-face-left')).to eq([false, false, 'Creatures face left', %w[battle-face left]])
        expect(press.('battle-bars-bottom')[0, 2]).to eq([true, false])
        expect(press.('battle-bars-doll')[0, 2]).to eq([false, true]) # under a doll that is not there
        suite.settings.merge!('battle-doll' => 'right', 'battle-doll-hurt-only' => false, 'battle-bars-place' => 'doll')
        expect(press.('battle-doll-right')[0]).to be(true)
        expect(press.('battle-doll-hurt-only')).to eq([false, false, 'Eyes, BACK and NERVES only where you are hurt', ['battle-doll-hurt-only', true]])
        expect(press.('battle-doll-debuffs')).to eq([true, false, 'Your debuffs at its left', ['battle-doll-debuffs', false]])
        expect(press.('battle-doll-hits')).to eq([true, false, 'The damage you take, as numbers over it', ['battle-doll-hits', false]])
        expect(press.('battle-bars-doll')).to eq([true, false, 'Under your doll (plain bars)', %w[battle-bars-place doll]])
        suite.settings['battle-bars'] = false
        expect(press.('battle-bars-bottom')[1]).to be(true)
      end

      it 'asks before left is chosen while the pictures facing left are not made, and says it in SETTINGS' do
        allow(suite::BattleArt).to receive(:face_left)
        asks = lambda do
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, Queue.new, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          %w[battle-doll-left battle-doll-right battle-doll-off battle-face-left battle-face-right].to_h { |key| [key, tree.each.find { |c| c.props[:key] == key }.props[:confirm]] }
        end
        options = lambda do |key|
          suite.dialog_settings_fields.find { |f| f[:key] == key }[:options].to_h { |o| [o[:value], o[:label]] }
        end
        suite.settings.merge!('battle-doll' => 'right', 'battle-face' => 'right')
        expect(asks.().values).to all(be_nil) # they are made (or there are none): nothing to ask
        expect(options.('battle-doll')).to eq(suite::BATTLE_DOLL_SIDES)
        expect(options.('battle-face')).to eq(suite::BATTLE_FACES)
        allow(suite::BattleArt).to receive(:left_owed).and_return([579, 30_932_992])
        said = asks.()
        expect(said.values_at('battle-doll-right', 'battle-doll-off', 'battle-face-right')).to all(be_nil)
        expect(said['battle-doll-left']).to eq(said['battle-face-left'])
        expect(said['battle-doll-left']).to include('579 pictures, about 29.5 MB', 'data/lode/creatures_left', 'Go ahead?')
        expect(said['battle-doll-left'].size).to be < 400
        expect(options.('battle-doll')).to eq(suite::BATTLE_DOLL_SIDES.merge('left' => 'Your doll at the left (first draws them facing left: 579 pictures, about 29.5 MB)'))
        expect(options.('battle-face')['left']).to eq('Creatures face left (first draws them facing left: 579 pictures, about 29.5 MB)')
        # Still one of the choices SETTINGS takes, by its value.
        field = suite.dialog_settings_fields.find { |f| f[:key] == 'battle-doll' }
        expect(suite.settings_typed(field, 'left')).to eq('left')
        # What is chosen already has nothing to ask.
        suite.settings['battle-doll'] = 'left'
        expect(asks.().values_at('battle-doll-left', 'battle-face-left')).to eq([nil, said['battle-face-left']])
        suite.settings.merge!('battle-doll' => 'right', 'battle-face' => 'left')
        expect(asks.().values_at('battle-doll-left', 'battle-face-left')).to eq([said['battle-doll-left'], nil])
        note = suite.settings_sections_grouped.find { |sec| sec[:name] == 'Battle' }[:more].find { |name, _, _| name == 'Your doll' }[2]
        expect(note).to include('data/lode/creatures_left', 'deleted', 'red number')
      end

      it 'leaves those menus off the simple page, which has no doll and no pictures' do
        menu = suite::SimpleMenu.new(suite::SIMPLE_MENU_SKIP)
        suite.style_menus(menu, Queue.new, %w[battle], {}, battle: { bars: 100 })
        words = menu.items.map { |it| it[0] == :head ? it[1] : it[2] }.join(' ')
        expect(words).to include('Your group along the top')
        expect(words).not_to match(/doll|face|NERVES/i)
        own = suite::SimpleMenu.new(suite::SIMPLE_MENU_SKIP)
        suite.style_menus(own, Queue.new, %w[doll], {})
        expect(own.items.map { |it| it[0] == :head ? it[1] : it[2] }.join(' ')).not_to include('NERVES') # (its wounds are read out, not drawn)
      end

      it 'has each in SETTINGS, on the pages of BATTLE and of DOLL, and puts them back with the part' do
        fields = suite.dialog_settings_fields.map { |f| f[:key] }
        expect(fields).to include(*keys)
        pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], ([*sec[:fields]] + Array(sec[:more]).flat_map { |_, list, _| list }).map { |f| f[:key] }] }
        expect(pages['Battle']).to include(*(keys - %w[doll-hurt-only]))
        expect(pages['Doll']).to include('doll-hurt-only')
        suite.settings.merge!('battle-doll' => 'left', 'battle-face' => 'left', 'battle-bars-place' => 'doll', 'battle-doll-hurt-only' => false, 'battle-doll-hits' => false, 'doll-hurt-only' => true, 'battle-doll-size' => 175)
        expect(suite.part_resets).to include('battle', 'doll')
        suite.part_reset('battle')
        suite.part_reset('doll')
        expect(suite.settings.values_at(*keys)).to eq(['right', 100, true, true, true, true, 'right', 'bottom', false, false])
      end

      it 'offers the same for the DOLL part: its eyes, BACK and NERVES only where you are hurt' do
        marks = ->(m) { suite.l6_part_layers('doll', m, src, 94, 182).then { |l| [l.count { |ly| ly[:src] == src[:eye] }, l.filter_map { |ly| ly[:text] } & %w[BACK NERVES]] } }
        clear = spec.busy_model(wounds: { 'head' => [2, 0] })
        expect(marks.(clear)).to eq([2, %w[BACK NERVES]])
        expect(marks.(clear.merge(doll_hurt: true))).to eq([0, []])
        expect(marks.(spec.busy_model(doll_hurt: true, wounds: { 'rightEye' => [1, 0], 'back' => [0, 2] }))).to eq([1, %w[BACK]])
        areas = ->(m) { suite.l6_part_layers('doll', m, src, 94, 182).select { |ly| ly[:kind] == :region }.map { |ly| ly[:key] } }
        expect(areas.(clear.merge(doll_hurt: true))).to eq(areas.(clear)) # every area is still there to click
        suite.dialog_handle([:dialog, :doll_hurt, true])
        expect(suite.settings['doll-hurt-only']).to be(true)
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
        events = Queue.new
        suite.style_menus(tb, events, ['doll'], {})
        btn = tb.build.each.find { |c| c.props[:key] == 'doll_hurt' }
        expect(btn.props).to include(checked: true, label: 'Eyes, BACK and NERVES only where I am hurt')
        tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
        expect(events.pop(true)).to eq([:dialog, :doll_hurt, false])
      end
    end

    describe 'with the map behind the creatures' do
      let(:top) { suite.title_px }
      let(:view) do
        { src: '/data/mapcache/wild.png', title: 'Wild Lands', room: 77, file: 'wild.png', offset: [0, 0], size: [2000, 1500], canvas: [2000, 1500], zoom: 0.66, opacity: 1.0,
          focus: [1000, 700], marker: [971, 671, 58, 58, 6], follow: true, menu_key: 'map_menu_0', tip: 'Wild Lands (wild.png) - room 77',
          links: [[900, 650, 990, 690, 'Click for Town']],
          exits: { size: 11, labels: [[1040, 690, 60, 14, 'go cave', 0]], dots: [[1020, 698, 0]], rooms: [[1100, 690, 20, 20, 0, nil]], tips: [[1090, 680, 1130, 720, 'out']] },
          notes: [[800, 500, 20, 20, 'a note up here']], tags: [[990, 760, 20, 20], [100, 100, 20, 20]] }
      end
      let(:me) { spec.busy_model.then { |m| m.merge(wounds: { 'rightArm' => [2, 0] }) } }
      let(:keys) { %w[battle-map battle-map-opacity battle-map-clicks battle-map-plates] }

      around do |example|
        was = keys.to_h { |k| [k, suite.settings[k]] }
        example.run
      ensure
        suite.settings.merge!(was)
        %i[@battle_field @battle_map_box @battle_map_pan].each { |v| suite.instance_variable_set(v, nil) }
      end

      before { allow(suite).to receive_messages(save_settings: nil, msg: nil) }

      def stage(list = [foe('1')], w: 700, h: 300, map: {}, seen: view, **more)
        look = { list: list, hits: {}, names: true, health: 'numbers', map: { opacity: 0.3, clicks: 'creatures', plates: true }.merge(map) }.merge(more)
        suite.l6_part_layers('battle', me.merge(battle: look, battle_map: seen), src, w, h)
      end

      def sheet(layers) = layers.find { |ly| ly[:kind] == :image && ly[:src] == view[:src] }
      def keyed(layers, start) = layers.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?(start) }

      it 'lies under everything of the part, your room in the middle of their side, as strong as asked' do
        l = stage([foe('1'), foe('2')])
        expect(l.first).to include(kind: :image, src: view[:src], w: 2000, h: 1500, opacity: 0.3)
        expect(l.first.values_at(:x, :y)).to eq([350 - 1000, top + ((300 - top) / 2) - 700])
        expect(l.count { |ly| ly[:src] == view[:src] }).to eq(1)
        expect(pictures(l).size).to eq(2)
        expect(pictures(l).map { |ly| l.index(ly) }.min).to be > l.index { |ly| ly[:text] == 'BATTLE' }
        expect(sheet(stage(map: { opacity: 1.0 }))[:opacity]).to eq(1.0)
        expect(sheet(drawn([foe('1')]))).to be_nil # not asked for
        expect(sheet(suite.l6_part_layers('battle', me.merge(battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers', map: { opacity: 0.3, clicks: 'creatures' } }), src, 700, 300))).to be_nil # no map to draw
        expect(stage(w: 100)).to eq(suite.l6_part_layers('battle', me.merge(battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers' }), src, 100, 300)) # no room for it
      end

      it 'fills their side whatever its size: the side never shows past an end of a map that is long enough, and a short one lies in the middle' do
        fit = suite.method(:battle_map_fit)
        expect(fit.(100, 600, 0, 2000, 1000)).to eq(100 + 300 - 1000)
        expect(fit.(100, 600, 0, 2000, 10)).to eq(100) # your room near the start: the map starts with the side
        expect(fit.(100, 600, 0, 2000, 1990)).to eq(100 + 600 - 2000) # near the end: it ends with it
        expect(fit.(100, 600, 50, 2000, 1050)).to eq(100 + 300 - 1050) # (a map that lies from 50 on its canvas)
        expect(fit.(100, 600, 0, 200, 150)).to eq(100 + 200) # shorter than the side: in its middle
        [[700, 300], [1600, 520], [420, 180]].each do |w, h|
          corner = sheet(stage(w: w, h: h, seen: view.merge(focus: [5, 5])))
          expect(corner.values_at(:x, :y)).to eq([0, top]), "#{w}x#{h}"
          far = sheet(stage(w: w, h: h, seen: view.merge(focus: [1995, 1495])))
          expect([far[:x] + far[:w], far[:y] + far[:h]]).to eq([w, h]), "#{w}x#{h}"
        end
        small = sheet(stage(seen: view.merge(size: [200, 100], focus: [100, 50])))
        expect(small.values_at(:x, :y)).to eq([250, top + ((300 - top - 100) / 2)])
        wide = sheet(stage(seen: view.merge(offset: [50, 40], canvas: [2100, 1580], focus: [1050, 740]))) # (the map in the middle of a larger canvas, as MAP can have it)
        expect(wide.values_at(:x, :y)).to eq(sheet(stage).values_at(:x, :y))
      end

      it 'is on the creatures\' side only: the heading, your doll\'s column and your bars have the part\'s background over it' do
        Thread.current[:lode_back] = suite.rgb(40, 20, 60)
        l = stage(doll: { side: 'left', debuffs: false, buffs: false, bars: false, hurt: true, size: 100 })
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }
        covers = l.select { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill && ly[:color] == suite.rgb(40, 20, 60) }
        side = l.find { |ly| ly[:key] == 'tgt_1' }
        x0 = side[:x1] - (side[:x1] % 1) # the side starts where the doll's column ends
        expect(line[:x]).to be < x0
        expect(covers.map { |ly| ly.values_at(:x, :y, :w, :h) }).to include([0, 0, 700, top])
        column = covers.find { |ly| ly[:x].zero? && ly[:y] == top }
        expect(column[:w]).to be_between(line[:x], x0)
        expect(column[:h]).to eq(300 - top)
        expect(sheet(l)[:x] + 1000).to eq(column[:w] + ((700 - column[:w]) / 2)) # your room in the middle of what is left
        expect(covers.map { |ly| l.index(ly) }.max).to be < l.index { |ly| ly[:text] == 'BATTLE' } # over the map, under all else
        expect(covers.map { |ly| l.index(ly) }.min).to be > l.index(sheet(l))
        right = stage(doll: { side: 'right', debuffs: false, buffs: false, bars: false, hurt: true, size: 100 })
        over = right.select { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill && ly[:color] == suite.rgb(40, 20, 60) }.find { |ly| ly[:y] == top }
        expect(over[:x] + over[:w]).to eq(700)
        expect(sheet(right)[:x] + 1000).to eq(over[:x] / 2)
        low = stage(bars: 100, h: 400) # your bars along the bottom
        foot = low.select { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill && ly[:color] == suite.rgb(40, 20, 60) }.find { |ly| ly[:y] > top }
        expect(foot[:y] + foot[:h]).to eq(400)
        expect(foot.values_at(:x, :w)).to eq([0, 700])
        expect(keyed(low, 'tgt_').map { |ly| ly[:y2] }.max).to be <= foot[:y]
        small = stage(seen: view.merge(size: [200, 100], focus: [100, 50])) # a map that does not reach them: nothing to hide
        expect(small.count { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill && ly[:color] == suite.rgb(40, 20, 60) }).to eq(0)
      ensure
        Thread.current[:lode_back] = nil
      end

      it 'has the map\'s own marks with it, those that lie in the side: the ring as strong as ever, the rest fainter with the map' do
        l = stage
        dx, dy = sheet(l).values_at(:x, :y)
        ring = l.find { |ly| ly[:kind] == :marker && ly[:shape] == :ring }
        expect(ring).to include(x: 971 + dx, y: 671 + dy, w: 58, h: 58, color: suite::MAP_RING)
        words = l.find { |ly| ly[:text] == 'go cave' }
        fade = suite::BATTLE_MAP_MARK_LEAST + ((1 - suite::BATTLE_MAP_MARK_LEAST) * 0.3)
        expect(words).to include(x: 1040 + dx, y: 690 + dy)
        expect(words[:foreground][:a]).to be_within(0.002).of(fade)
        plate = l[l.index(words) - 1]
        expect(plate[:color][:a]).to be_within(0.002).of(suite::MAP_EXIT_BACK[:a] * fade)
        crosses = l.select { |ly| ly[:kind] == :marker && ly[:shape] == :cross }
        expect(crosses.map { |ly| ly.values_at(:x, :y) }).to eq([[990 + dx, 760 + dy]]) # the other is off the side
        expect(l.none? { |ly| ly[:text] == suite::U8[0x2691] }).to be(true) # the note is over the strip: left out, not cut
        expect([ring, words, plate, *crosses].map { |ly| l.index(ly) }.max).to be < l.index { |ly| ly[:text] == 'BATTLE' }
        strong = stage(map: { opacity: 1.0 }).find { |ly| ly[:text] == 'go cave' }
        expect(strong[:foreground][:a]).to eq(suite::MAP_EXIT_COLORS[0][:a])
        many = stage(seen: view.merge(tags: Array.new(400) { |i| [900 + (i % 20), 700 + (i / 20), 4, 4] }))
        expect(many.count { |ly| ly[:kind] == :marker && ly[:shape] == :cross }).to be < suite::BATTLE_MAP_MARKS
        expect(many.count { |ly| ly[:kind] == :marker && ly[:shape] == :ring }).to eq(1) # the crosses make way, not the ring or the ways out
        expect(many.count { |ly| ly[:text] == 'go cave' }).to eq(1)
        expect(many.size).to be <= suite::LAYER_LIMIT
        expect(l.select { |ly| %i[marker label].include?(ly[:kind]) || ly[:kind] == :region }.flat_map { |ly| ly.values_at(:x, :y, :x1, :y1).compact }.min).to be >= 0
      end

      it 'has a strip along its top: the map and your room, MENU, FOLLOW, where clicks go, how strong it is and its zoom' do
        l = stage
        said = words(l)
        expect(said).to include("MAP  Wild Lands  #77", 'MENU', 'FOLLOW', 'CLICKS: CREATURES', 'OPACITY', '30%', 'ZOOM', '66%', 'x')
        expect(words(stage(seen: view.merge(uid: 'u7120')))).to include('MAP  Wild Lands  #77  u7120') # with the MAP's switch for it on
        buttons = l.select { |ly| ly[:kind] == :region && ly[:activates] }.map { |ly| ly[:key] }
        expect(buttons).to include('bmap_off', 'map_zoom_in', 'map_zoom_out', 'bmap_more', 'bmap_less', 'bmap_clicks', 'map_follow', 'bmap_menu')
        strip = keyed(l, 'bmap_') + keyed(l, 'map_')
        expect(strip).to all(satisfy { |ly| ly[:y1] >= top && ly[:y2] <= top * 2 && ly[:x1] >= 0 && ly[:x2] <= 700 })
        order = %w[bmap_menu map_follow bmap_clicks bmap_less bmap_more map_zoom_out map_zoom_in bmap_off].map { |k| l.find { |ly| ly[:key] == k }[:x1] }
        expect(order).to eq(order.sort)
        expect(l.find { |ly| ly[:key] == 'tgt_1' }[:y1]).to eq(top * 2) # the creatures start under it
        expect(l.find { |ly| ly[:key] == 'bmap_title' }[:label]).to eq('Wild Lands (wild.png) - room 77')
        aimed = stage(map: { clicks: 'map' })
        expect(words(aimed)).to include('CLICKS: MAP')
        expect(aimed.find { |ly| ly[:key] == 'bmap_clicks' }.values_at(:x1, :x2)).to eq(l.find { |ly| ly[:key] == 'bmap_clicks' }.values_at(:x1, :x2)) # it does not move as it changes
        tight = stage(w: 260)
        expect(tight.select { |ly| ly[:kind] == :region }.map { |ly| ly[:x1] }.min).to be >= 0
        expect(tight.select { |ly| ly[:kind] == :label }.map { |ly| ly[:x] }.min).to be >= 0
        expect(keyed(tight, 'bmap_off').size).to eq(1)
        expect(words(tight)).not_to include('MAP  Wild Lands  #77') # the name makes way first
        (120..460).step(7) do |w|
          narrow = stage(w: w)
          strip = narrow.select { |ly| ly[:y].to_f.between?(top, (top * 2) - 1) || ly[:y1].to_f.between?(top, (top * 2) - 1) }
          expect(strip.select { |ly| ly.key?(:w) }).to all(satisfy { |ly| ly[:w].positive? && ly[:x] >= 0 && ly[:x] + ly[:w] <= w }), "#{w} wide"
          expect(strip.select { |ly| ly.key?(:x1) }).to all(satisfy { |ly| ly[:x1] >= 0 && ly[:x2] <= w && ly[:x2] > ly[:x1] }), "#{w} wide"
          name = narrow.find { |ly| ly[:key] == 'bmap_title' }
          expect(name[:x2] - name[:x1]).to be >= 24 if name
        end
        none = stage(seen: { note: 'No map for this room', follow: false, menu_key: 'map_menu_0', room: 77 })
        expect(words(none)).to include('MAP  No map for this room  #77', 'MENU', 'FOLLOW', 'OPACITY')
        expect(words(none)).not_to include('ZOOM')
        expect(none.none? { |ly| ly[:kind] == :image && ly[:src].to_s.include?('mapcache') }).to be(true)
        grouped = stage(group: [{ name: 'Someone', group: true, hp: [10, 20] }], people: { group: true, room: false, hurt: false, align: 'center' })
        expect(grouped.find { |ly| ly[:key] == 'grp_0' }[:y1]).to eq(top * 2)
        expect(grouped.find { |ly| ly[:key] == 'tgt_1' }[:y1]).to be > top * 2
      end

      it 'moves the map off your room by the keys, never past its ends, and has it on you again with a new room or the centre key' do
        axes = [[0, 2000, 500, 300], [0, 1500, 400, 200]] # the map from 0, 2000 by 1500, you at 500, 400, the side 300 by 200
        expect(suite.battle_map_pan_in(['m', 500, 400], axes)).to eq([0, 0])
        expect(suite.battle_map_pan_step(1, 0)).to be(true)
        expect(suite.battle_map_pan).to eq([100, 0]) # a third of the side
        9.times { suite.battle_map_pan_step(-1, -1) }
        expect(suite.battle_map_pan).to eq([150 - 500, 100 - 400]) # the side's middle stays on the map
        expect(suite.battle_map_pan_step(-1, 0)).to be(false) # at its end: nothing to draw again
        expect(suite.battle_map_pan_in(['m', 500, 400], axes)).to eq([-350, -300])
        expect(suite.battle_map_pan_in(['m', 620, 400], axes)).to eq([0, 0]) # your next room
        suite.battle_map_pan_step(0, 1)
        expect(suite.battle_map_pan_home).to be(true)
        expect(suite.battle_map_pan).to eq([0, 0])
        expect(suite.battle_map_pan_in(['small', 50, 50], [[0, 100, 50, 300], [0, 100, 50, 200]])).to eq([0, 0])
        expect(suite.battle_map_pan_step(1, 1)).to be(false) # a map smaller than the side lies in its middle
        # the map drawn by it: its picture lies that much further left
        at = ->(pan) { suite.battle_map_pan_to(*pan) && nil || stage.find { |ly| ly[:kind] == :image && ly[:src] == view[:src] }.values_at(:x, :y) }
        home = at.([0, 0])
        suite.battle_map_pan_step(1, 0)
        moved = stage.find { |ly| ly[:kind] == :image && ly[:src] == view[:src] }.values_at(:x, :y)
        expect([home[0] - moved[0], moved[1]]).to eq([suite.battle_map_pan[0], home[1]])
      ensure
        suite.instance_variable_set(:@battle_map_pan, nil)
      end

      it 'has Shift and an arrow move the map wherever the caret is, Shift+Home and Shift+C put it back, and leaves a macro its key' do
        allow(suite).to receive(:map_keys?).and_return(true)
        allow(suite).to receive(:macro_has?) { |key| key == ['ArrowUp', 1] }
        keys = suite.map_keys_keymap([{ code: 'F1', state: 0 }, { code: 'Home', state: 1 }])
        expect(keys.map { |k| k.values_at(:code, :state, :in_text) }).to eq([['ArrowLeft', 1, true], ['ArrowRight', 1, true], ['ArrowDown', 1, true], ['Home', 1, true],
                                                                            ['KeyC', 1, false], ['F1', 0, nil]]) # (a capital C still types)
        expect(suite.map_keys_key?(['ArrowLeft', 1])).to be(true)
        expect([['ArrowLeft', 0], ['ArrowUp', 1], ['KeyC', 0], ['KeyX', 1]].map { |key| suite.map_keys_key?(key) }).to all(be(false))
        allow(suite).to receive_messages(part_shown?: false, battle_map?: true)
        suite.battle_map_pan_in(['m', 500, 400], [[0, 2000, 500, 300], [0, 1500, 400, 200]])
        expect(suite.kb_key('ArrowRight', 1)).to be(true)
        expect(suite.kb_key('ArrowDown', 1)).to be(true)
        expect(suite.battle_map_pan).to eq([100, 67])
        expect(suite.kb_key('KeyC', 1)).to be(true)
        expect(suite.battle_map_pan).to eq([0, 0])
        allow(suite).to receive(:map_keys?).and_call_original
        allow(LodeMap).to receive(:settings).and_return({ 'shift_keys' => false })
        expect(suite.map_keys?).to be(false)
        expect(suite.map_keys_keymap([])).to eq([])
      ensure
        suite.instance_variable_set(:@battle_map_pan, nil)
      end

      it 'leaves clicks and hovers to the creatures, or gives them to the map: then a click is one on the map, and the creatures take none' do
        l = stage(hazards: ['a roiling gas cloud'])
        expect(keyed(l, 'tgt_').size).to eq(1)
        expect(keyed(l, 'tip_haz_').size).to eq(1)
        expect(keyed(l, 'map_link_') + keyed(l, 'map_exit_') + keyed(l, 'map_note_') + keyed(l, suite::BATTLE_MAP_AREA)).to be_empty
        expect(suite.l6_part_layers('battle', me.merge(battle: { list: [foe('1')], hits: {}, names: true, health: 'numbers' }), src, 700, 300).size).to be < l.size
        group = { group: [{ name: 'Someone', group: true, hp: [10, 20] }], people: { group: true, room: false, hurt: false, align: 'center' } }
        aimed = stage(hazards: ['a roiling gas cloud'], map: { clicks: 'map' }, **group)
        expect(keyed(aimed, 'tgt_') + keyed(aimed, 'tip_haz_')).to be_empty
        expect(keyed(aimed, 'grp_').size).to eq(1) # the players along the top are no part of the map's
        field = suite.instance_variable_get(:@battle_field)[:top]
        expect(field).to be > top * 2
        dx, dy = sheet(aimed).values_at(:x, :y)
        expect(keyed(aimed, 'map_link_').map { |ly| ly.values_at(:x1, :y1, :x2, :y2, :label) }).to eq([[900 + dx, [650 + dy, field].max, 990 + dx, 690 + dy, 'Click for Town']])
        expect(keyed(aimed, 'map_exit_').map { |ly| ly[:label] }).to eq(['out'])
        expect(suite.battle_map(src, { map: { opacity: 0.3, clicks: 'creatures' } }, view, [0, top, 700, 300 - top], [700, 300])[:tips]).to eq([])
        expect(suite.battle_map(src, { map: { opacity: 0.3, clicks: 'map' } }, view, [0, top, 700, 300 - top], [700, 300])[:tips].size).to eq(2)
        # One that lies half under the players starts where they end, and one wholly under them is left out.
        ways = view.merge(exits: view[:exits].merge(tips: [[1000, field - dy - 10, 1040, field - dy + 20, 'up'], [1100, field - dy - 14, 1140, field - dy - 2, 'over']]))
        under = keyed(stage(map: { clicks: 'map' }, seen: ways, **group), 'map_exit_')
        expect(under.map { |ly| ly.values_at(:y1, :y2, :label) }).to eq([[field, field + 20, 'up']])
        expect(keyed(aimed, 'map_note_')).to be_empty # over the strip
        area = aimed.find { |ly| ly[:key] == suite::BATTLE_MAP_AREA }
        expect(area).to include(x1: 0, y1: field, x2: 700, y2: 300)
        expect(area).not_to have_key(:label)
        expect(aimed.index(area)).to be > aimed.index { |ly| ly[:key] == 'grp_0' }
        doll = stage(map: { clicks: 'map' }, doll: { side: 'left', debuffs: false, buffs: false, bars: false, hurt: true, size: 100 })
        side = doll.find { |ly| ly[:key] == suite::BATTLE_MAP_AREA }
        expect(side[:x1]).to be > 90
        expect(doll.select { |ly| ly[:kind] == :region && ly[:x2] <= side[:x1] }).not_to be_empty # the doll keeps its own clicks
      end

      it 'puts a dark plate behind the names and words that stand on it, unless they are asked off' do
        back = suite::BG.merge(a: suite::BATTLE_MAP_PLATE)
        group = { group: [{ name: 'Someone', group: true, hp: [10, 20] }], people: { group: true, room: false, hurt: false, align: 'center' } }
        l = stage([foe('1', target: true), foe('2', name: 'a much longer name of a warg')], hazards: ['a roiling gas cloud'], **group)
        expect(Thread.current[:lode_plate]).to be_nil # (nothing drawn after BATTLE gets one)
        plated = lambda do |text|
          at = l.index { |ly| ly[:text] == text }
          [l[at - 1], l[at]]
        end
        name = l.find { |ly| ly[:text] == 'niveous giant warg' }
        plate, = plated.('niveous giant warg')
        expect(plate).to include(kind: :rectangle, mode: :fill, color: back, y: name[:y], h: name[:h])
        wide = suite.text_w('niveous giant warg', suite::BODY_SIZE, strong: true)
        expect(plate[:w]).to be_between(wide, wide + 8)
        expect(plate[:x] + (plate[:w] / 2.0)).to be_within(1).of(name[:x] + (name[:w] / 2.0))
        expect(l.count { |ly| ly[:kind] == :rectangle && ly[:color] == back }).to be >= 5 # the strip, two names, the hazard, the player
        member = l.find { |ly| ly[:text] == 'Someone' }
        box = l.select { |ly| ly[:kind] == :rectangle && ly[:color] == back }.find { |ly| ly[:y] == l.find { |r| r[:key] == 'grp_0' }[:y1] }
        expect(box[:x]).to be <= member[:x]
        expect(box[:x] + box[:w]).to be >= l.find { |r| r[:key] == 'grp_0' }[:x2]
        bare = stage([foe('1', target: true), foe('2')], map: { plates: false }, hazards: ['a roiling gas cloud'], **group)
        expect(bare.count { |ly| ly[:kind] == :rectangle && ly[:color] == back }).to eq(1) # the strip has its own
        expect(bare.size).to be < l.size
        expect(drawn([foe('1')]).count { |ly| ly[:kind] == :rectangle && ly[:color][:a] == suite::BATTLE_MAP_PLATE }).to eq(0) # none without the map
        none = stage([], dead: false)
        expect(none[none.index { |ly| ly[:text] == 'No creatures' } - 1]).to include(kind: :rectangle, color: back)
      end

      describe 'as a setting' do
        it 'starts off, at 30 percent, with clicks on the creatures and plates behind the words' do
          expect(suite::DEFAULT_SETTINGS.values_at(*keys)).to eq([false, 30, 'creatures', true])
        end

        it 'is read only while BATTLE is a part of the board itself, and not on the simple page' do
          suite.settings.merge!('battle-map' => false, 'battle-map-opacity' => 30, 'battle-map-clicks' => 'creatures', 'battle-map-plates' => true)
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:map)
          expect(suite.battle_map?(shown)).to be(false)
          suite.settings['battle-map'] = true
          expect(suite.battle_state(shown, { list: [] })[:map]).to eq(opacity: 0.3, clicks: 'creatures', plates: true, pan: [0, 0])
          suite.settings.merge!('battle-map-opacity' => 70, 'battle-map-clicks' => 'map', 'battle-map-plates' => false)
          expect(suite.battle_state(shown, { list: [] })[:map]).to eq(opacity: 0.7, clicks: 'map', plates: false, pan: suite.battle_map_moves)
          suite.settings.merge!('battle-map-opacity' => 500, 'battle-map-clicks' => 'elsewhere')
          expect(suite.battle_state(shown, { list: [] })[:map]).to include(opacity: 1.0, clicks: 'creatures')
          suite.settings['battle-map-opacity'] = 1
          expect(suite.battle_map_opacity).to eq(10)
          panel = { rects: { 'cp_1' => [0, 0, 600, 200] }, panels: { 'cp_1' => { parts: %w[battle] } } }
          expect(suite.battle_state(panel, { list: [] })).not_to be_nil
          expect(suite.battle_state(panel, { list: [] })).not_to have_key(:map) # nothing cuts the map off at a part's edge there
          expect(suite.battle_map?(nil)).to be(false)
          suite.settings.delete('battle-map')
          expect(suite.battle_map?(shown)).to be(false) # never asked for: off
          suite.settings['battle-map'] = true
          suite.dialog_handle([:dialog, :battle_set, 'battle-map-plates', true])
          expect(suite.battle_state(shown, { list: [] })[:map][:plates]).to be(true)
          suite.dialog_handle([:dialog, :battle_set, 'battle-map', false])
          expect(suite.battle_map?(shown)).to be(false)
          suite.settings['battle-map'] = true
          allow(suite).to receive(:simple?).and_return(true)
          expect(suite.battle_map?(shown)).to be(false)
        end

        it 'is stronger and fainter by whole steps, from the strip and the menu, and the strip turns it off and sends the clicks' do
          suite.settings.merge!('battle-map' => true, 'battle-map-opacity' => 30, 'battle-map-clicks' => 'creatures')
          suite.handle_region('bmap_more')
          expect(suite.settings['battle-map-opacity']).to eq(40)
          suite.settings['battle-map-opacity'] = 45
          suite.handle_region('bmap_more')
          expect(suite.settings['battle-map-opacity']).to eq(50)
          suite.settings['battle-map-opacity'] = 45
          suite.handle_region('bmap_less')
          expect(suite.settings['battle-map-opacity']).to eq(40)
          suite.dialog_handle([:dialog, :battle_map_step, -1])
          expect(suite.settings['battle-map-opacity']).to eq(30)
          5.times { suite.dialog_handle([:dialog, :battle_map_step, -1]) }
          expect(suite.settings['battle-map-opacity']).to eq(10)
          12.times { suite.dialog_handle([:dialog, :battle_map_step, 1]) }
          expect(suite.settings['battle-map-opacity']).to eq(100)
          suite.handle_region('bmap_clicks')
          expect(suite.settings['battle-map-clicks']).to eq('map')
          suite.handle_region('bmap_clicks')
          expect(suite.settings['battle-map-clicks']).to eq('creatures')
          suite.dialog_handle([:dialog, :battle_set, 'battle-map-clicks', 'nowhere'])
          expect(suite.settings['battle-map-clicks']).to eq('creatures')
          expect(::LodeMap).to receive(:click).with('bmap_menu')
          suite.handle_region('bmap_menu')
          expect(::LodeMap).to receive(:click).with('map_follow')
          suite.handle_region('map_follow')
          suite.handle_region('bmap_off')
          expect(suite.settings['battle-map']).to be(false)
          expect(suite).to have_received(:save_settings).at_least(:once)
        end

        it 'has a menu of its own on the part, whose choices wait for it to show' do
          press = lambda do |key|
            events = Queue.new
            tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
            suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
            tree = tb.build
            expect(tree.each.find { |c| c.props[:key] == 'battle-map-menu' }.props).to include(menu: 'submenu', label: 'The map behind the creatures')
            btn = tree.each.find { |c| c.props[:key] == key }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).drop(1) unless events.empty?)]
          end
          suite.settings.merge!('battle-map' => false, 'battle-map-opacity' => 30, 'battle-map-clicks' => 'creatures', 'battle-map-plates' => true)
          expect(press.('battle-map')).to eq([false, false, 'Show it', [:battle_set, 'battle-map', true]])
          expect(press.('battle-map-clicks-map').first(2)).to eq([false, true])
          expect(press.('battle-map-up').values_at(1, 2)).to eq([true, 'Stronger (now 30%)'])
          expect(press.('battle-map-plates').first(2)).to eq([true, true])
          suite.settings['battle-map'] = true
          expect(press.('battle-map')).to eq([true, false, 'Show it', [:battle_set, 'battle-map', false]])
          expect(press.('battle-map-clicks-creatures')).to eq([true, false, suite::BATTLE_MAP_CLICKS['creatures'], [:battle_set, 'battle-map-clicks', 'creatures']])
          expect(press.('battle-map-clicks-map')).to eq([false, false, suite::BATTLE_MAP_CLICKS['map'], [:battle_set, 'battle-map-clicks', 'map']])
          expect(press.('battle-map-up')).to eq([false, false, 'Stronger (now 30%)', [:battle_map_step, 1]])
          expect(press.('battle-map-down')).to eq([false, false, 'Fainter', [:battle_map_step, -1]])
          expect(press.('battle-map-plates')).to eq([true, false, 'Dark plates behind the names and words on it', [:battle_set, 'battle-map-plates', false]])
          suite.settings['battle-map-opacity'] = 100
          expect(press.('battle-map-up')[1]).to be(true)
          suite.settings['battle-map-opacity'] = 10
          expect(press.('battle-map-down')[1]).to be(true)
        end

        it 'is in SETTINGS on the page of BATTLE, goes back with the part, and is not offered on the simple page' do
          fields = suite.dialog_settings_fields.to_h { |f| [f[:key], f] }
          expect(fields.keys).to include(*keys)
          expect(fields['battle-map-opacity']).to include(type: :number_input, min: 10, max: 100, step: 10)
          pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], Array(sec[:more]).to_h { |name, list, _| [name, list.map { |f| f[:key] }] }] }
          expect(pages['Battle']['The map behind the creatures']).to eq(keys)
          suite.settings.merge!('battle-map' => true, 'battle-map-opacity' => 80, 'battle-map-clicks' => 'map', 'battle-map-plates' => false)
          suite.part_reset('battle')
          expect(suite.settings.values_at(*keys)).to eq([false, 30, 'creatures', true])
          expect('battle-map-menu').to match(suite::SIMPLE_MENU_SKIP)
          expect('battle-map-clicks-map').to match(suite::SIMPLE_MENU_SKIP)
        end
      end

      describe 'on the page' do
        let(:look) { { list: [foe('1')], hits: {}, names: true, health: 'numbers', map: { opacity: 0.3, clicks: 'creatures', plates: true } } }
        let(:events) { Queue.new }

        before do
          @was = suite.settings.dup
          suite.l6_save('battle', on: true)
          suite.l6_save('map', on: false)
        end

        after { suite.settings.replace(@was) if @was }

        def page(battle, seen = view, **more)
          tb = @tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.render(tb, { window: [1500, 900] }.merge(spec.busy_model(l6: suite.l6_view, battle: battle, battle_map: seen, **more)), spec.art, events)
          @tree = tb.build
        end

        def part = @tree.each.find { |c| c.props[:key] == 'l6p_battle' }
        def bound(event) = @tb.instance_variable_get(:@bindings)[[part.cid, event]]

        def found(key) = @tree.each.find { |c| c.props[:key].to_s.match?(key) }
        def hears(node, event) = @tb.instance_variable_get(:@bindings)[[node.cid, event]]
        def sheets = @tree.each.select { |c| c.type.to_s == 'composite' && Array(c.props[:layers]).any? { |ly| ly[:src] == view[:src] } }
        def report(**more) = Struct.new(:payload).new(more)

        let(:aimed) { look.merge(map: look[:map].merge(clicks: 'map', pan: 0)) }

        it 'draws the map in the part, under everything, while clicks are the creatures\'' do
          page(look)
          expect(part.props[:layers][1][:src]).to eq(view[:src]) # (over the part's own background)
          expect(part.props[:context_menu]).to eq('l6cm_battle')
          expect(sheets).to eq([part])
          expect(found(/\Al6bmap_/)).to be_nil
          page(aimed, nil) # no map's view: nothing of it
          expect(found(/\Al6bmap_/)).to be_nil
          expect(sheets).to be_empty
        end

        it 'has the browser move the map while clicks are the map\'s: in a box of its own, under the creatures, and a click on it is one on the map' do
          page(aimed)
          box = found(/\Al6bmap_\d+\z/)
          over = found(/\Al6bmap_over\z/)
          canvas = found(/\Al6bmap_canvas\z/)
          expect(sheets).to eq([canvas])
          expect(@tree.each.to_a.then { |all| [part, box, canvas, over].map { |c| all.index(c) } }).to eq(@tree.each.to_a.then { |all| [part, box, canvas, over].map { |c| all.index(c) }.sort })
          expect([box.type.to_s, box.props[:scrollbars]]).to eq(['scroll', false])
          expect(over.placement).to include(pass_through: true) # the pointer goes through them to the map
          words = ->(c) { c.props[:layers].filter_map { |ly| ly[:text] } }
          expect(words.(over)).to include('giant warg')
          expect(words.(part)).not_to include('giant warg') # (once, not under the map too)
          expect(words.(part)).to include('BATTLE', 'FOLLOW')
          expect(over.props[:layers].none? { |ly| ly[:kind].to_s == 'region' }).to be(true)
          # your room in the middle of it
          scale = canvas.props[:scale]
          start = box.props[:initial_scroll]
          expect(start[:x] + (box.props[:width] / 2.0)).to be_within(2).of(view[:focus][0] * scale)
          expect(start[:y] + (box.props[:height] / 2.0)).to be_within(2).of(view[:focus][1] * scale)
          expect(canvas.props).to include(width: 2000, height: 1500, surface_events: true, context_menu: 'l6cm_battle')
          expect(canvas.props[:layers].map { |ly| ly[:label] }).to include('Click for Town', 'a note up here') # all of it: a drag brings any of it in
          hears(canvas, :surface_activate).call(report(x: 1000, y: 700, button: 'primary', modifiers: [:shift]))
          expect(events.pop(true)).to eq([:map, :surface, { x: 1000, y: 700, button: 'primary', modifiers: [:shift] }])
          hears(canvas, :surface_activate).call(report(x: 1000, y: 700, button: 'secondary', modifiers: [])) # BATTLE's own menu
          expect(events).to be_empty
          hears(canvas, :zoom).call(report(direction: :in))
          expect(events.pop(true)).to eq([:map, :zoom, 'in'])
        end

        it 'goes on from where a drag left it after clicks were the creatures\' for a while' do
          page(aimed)
          first = found(/\Al6bmap_\d+\z/)
          at = first.props[:initial_scroll]
          scrolled = hears(first, :scrolled)
          scrolled.call(report(position_x: at[:x] + 92, position: at[:y] - 62))
          page(look)
          expect(found(/\Al6bmap_/)).to be_nil
          page(aimed)
          back = found(/\Al6bmap_\d+\z/)
          expect(back.props[:key]).not_to eq(first.props[:key])
          expect(back.props[:initial_scroll][:x]).to be_within(1).of(at[:x] + 92)
          expect(back.props[:initial_scroll][:y]).to be_within(1).of(at[:y] - 62)
          scrolled.call(report(position_x: 0, position: 0)) # a late word of the box that is gone
          page(aimed)
          expect(found(/\Al6bmap_\d+\z/).props.values_at(:key, :initial_scroll)).to eq(back.props.values_at(:key, :initial_scroll))
        end

        it 'says where the map starts once: a redraw leaves it where a drag put it, the keys go on from there, and a new room has it on you' do
          page(aimed)
          first = found(/\Al6bmap_\d+\z/)
          scale = found(/\Al6bmap_canvas\z/).props[:scale]
          start = first.props[:initial_scroll]
          before = hears(first, :scrolled)
          before.call(report(position_x: start[:x] + (90 * scale).round, position: start[:y] - (60 * scale).round))
          expect(suite.battle_map_pan.zip([90, -60])).to all(satisfy { |got, want| (got - want).abs <= 1 })
          expect(events).to be_empty # the browser has moved it: nothing to draw
          page(aimed)
          expect(found(/\Al6bmap_\d+\z/).props.values_at(:key, :initial_scroll)).to eq(first.props.values_at(:key, :initial_scroll))
          moves = suite.battle_map_moves
          step = suite.instance_variable_get(:@battle_map_step)[0]
          suite.battle_map_pan_step(-1, 0)
          expect(suite.battle_map_moves).to eq(moves + 1) # (which has the page drawn)
          page(aimed)
          keyed = found(/\Al6bmap_\d+\z/)
          expect(keyed.props[:key]).not_to eq(first.props[:key])
          expect(keyed.props[:initial_scroll][:x]).to be_within(3).of(start[:x] + ((90 - step) * scale))
          before.call(report(position_x: 0, position: 0)) # a late word from the box before
          expect(suite.battle_map_pan[0]).to be_within(1).of(90 - step)
          page(aimed, view.merge(focus: [1100, 700]))
          expect(suite.battle_map_pan).to eq([0, 0])
          at = found(/\Al6bmap_\d+\z/).props
          expect(at[:initial_scroll][:x] + (at[:width] / 2.0)).to be_within(2).of(1100 * scale)
        end

        it 'lays a map smaller than the box in its middle, and its clicks and marks with it' do
          small = { size: [300, 90], canvas: [300, 90], focus: [150, 45], marker: [140, 35, 20, 20, 2], links: [], notes: [], tags: [], exits: {} }
          page(aimed, view.merge(small))
          canvas = found(/\Al6bmap_canvas\z/)
          x, y = canvas.props[:layers][0].values_at(:x, :y)
          expect(x).to eq((canvas.props[:width] - 300) / 2)
          expect(canvas.props[:layers].find { |ly| ly[:shape].to_s == 'ring' }.values_at(:x, :y)).to eq([140 + x, 35 + y])
          expect(found(/\Al6bmap_\d+\z/).props[:initial_scroll]).to eq(x: 0, y: 0)
          hears(canvas, :surface_activate).call(report(x: x + 150, y: y + 45, button: 'primary', modifiers: []))
          expect(events.pop(true)[2]).to include(x: 150, y: 45)
        end

        it 'keeps the buttons of your group over the map, and the doll\'s beside it' do
          group = { group: [{ name: 'Someone', group: true, hp: [10, 20] }], people: { group: true, room: false, hurt: false, align: 'center' } }
          page(aimed.merge(group))
          band = found(/\Al6bmap_band\z/)
          keys = band.props[:layers].map { |ly| ly[:key].to_s }
          expect(keys).to eq(['grp_0'])
          expect(band.props[:height]).to be < found(/\Al6bmap_over\z/).props[:height]
          expect(band.placement).not_to include(pass_through: true)
          page(aimed.merge(doll: { side: 'left', debuffs: false, buffs: false, bars: false, hurt: true, size: 100 }))
          expect(found(/\Al6bmap_over\z/).placement[:x]).to be > part.placement[:x] + 50
          expect(part.props[:layers].count { |ly| ly[:kind].to_s == 'region' && ly[:activates] }).to be > 3
        end

        it 'leaves the map in the part while the layout is arranged' do
          page(aimed.merge(list: [foe('1')]), view, l6: suite.l6_view.merge(arrange: true))
          expect(found(/\Al6bmap_/)).to be_nil
          expect(sheets).to eq([part])
        end

        it 'has the map\'s menu and its boxes under the strip while the MAP part does not show' do
          page(look, view.merge(menu_open: true, menu_from: :battle, menu: {}))
          menu = @tree.each.find { |c| c.props[:key] == 'map_menu_0' }
          expect(menu.props).to include(menu: 'context', open: true)
          rect = suite.l6_view[:rects]['battle']
          scale = @tree.each.find { |c| c.props[:key] == 'l6p_battle' }.props[:scale]
          expect(menu.props[:popup_position][1]).to be_within(2).of(((suite.l6_top + rect[1] + (suite.title_px * 2)) * scale).round)
          expect(menu.props[:popup_position][0]).to be_between((rect[0] * scale).floor, ((rect[0] + rect[2]) * scale).ceil)
          expect(@tree.each.find { |c| c.props[:key] == 'l6map_dialog' }).to be_nil
          page(look, view.merge(dialog: { kind: :find, rev: 1, text: '' }))
          expect(@tree.each.find { |c| c.props[:key] == 'l6map_dialog' }).not_to be_nil
          page(look.except(:map), view.merge(menu_open: true, dialog: { kind: :find, rev: 1, text: '' })) # the map is not behind them: neither
          expect(@tree.each.find { |c| c.props[:key] == 'map_menu_0' || c.props[:key] == 'l6map_dialog' }).to be_nil
        end

        it 'opens the menu where MENU was clicked while both show: under BATTLE\'s strip, or at the MAP part' do
          suite.l6_save('map', on: true)
          at = lambda do |from|
            seen = view.merge(menu_open: true, menu_from: from, menu: {})
            page(look, seen, map: seen)
            @tree.each.find { |c| c.props[:key] == 'map_menu_0' }.props[:popup_position]
          end
          rect = suite.l6_view[:rects]['battle']
          other = suite.l6_view[:rects]['map']
          expect(rect.first(2)).not_to eq(other.first(2))
          expect(at.(:battle)).not_to eq(at.(nil))
          expect(at.(:battle)[1] <=> at.(nil)[1]).to eq(rect[1] + suite.title_px <=> other[1]) # (in page pixels: the one that is lower on the board is lower)
        end

        it 'keeps the part\'s outline over the map, which runs to its edge' do
          suite.settings['part-outlines'] = true
          outlined = ->(battle) { page(battle).then { part.props[:layers].select { |ly| ly[:kind].to_s == 'rectangle' && ly[:mode].to_s == 'stroke' } } }
          plain = outlined.(look.except(:map))
          expect(plain.size).to eq(1)
          over = outlined.(look)
          expect(over.count(plain.first)).to eq(2) # (the map has outlines of its own: the rooms your ways lead to)
          expect(part.props[:layers].last).to eq(plain.first)
        end
      end

      describe 'and the map it is' do
        let(:map) { ::LodeMap }
        let(:state) { %i[@backdrop @link_point @map @menu_from @menu_open @menu_rev @menu_full @note_target] }

        around do |example|
          saved = state.to_h { |v| [v, map.instance_variable_get(v)] }
          example.run
        ensure
          saved.each { |v, val| map.instance_variable_set(v, val) }
        end

        before do
          allow(suite).to receive(:board?).and_return(true)
          allow(map).to receive_messages(drawn: { src: 'a.png', menu_key: 'map_menu_1' }, suite: { 'design' => 'L6' })
        end

        it 'is the MAP part\'s own, drawn for BATTLE also while that part is hidden' do
          allow(map).to receive(:shown?).and_return(false)
          expect(map.state).to be_nil
          expect(map.backdrop).to be_nil
          expect(map).not_to have_received(:drawn)
          expect(map.state(behind: true)).to be_nil # the part still does not show
          expect(map.backdrop).to eq(src: 'a.png', menu_key: 'map_menu_1')
          expect(map.state).to be_nil
          expect(map.backdrop).to be_nil # no longer asked for
          allow(map).to receive(:shown?).and_return(true)
          expect(map.state(behind: true)).to equal(map.backdrop) # one view for both
          expect(map.state).to eq(src: 'a.png', menu_key: 'map_menu_1')
          expect(map.backdrop).to be_nil
          allow(suite).to receive(:board?).and_return(false)
          expect(map.state(behind: true)).to be_nil
          expect(map.backdrop).to be_nil
        end

        it 'is held on your ring, else on where a link to this map led, else on the middle of the map' do
          map.instance_variable_set(:@map, 'wild.png')
          map.instance_variable_set(:@link_point, nil)
          expect(map.focus([100, 200, 58, 58, 6], 0.5, 10, 20, 800, 600)).to eq([129, 229])
          expect(map.focus(nil, 0.5, 10, 20, 800, 600)).to eq([410, 320])
          map.instance_variable_set(:@link_point, ['wild.png', 300, 500])
          expect(map.focus(nil, 0.5, 10, 20, 800, 600)).to eq([160, 270])
          expect(map.focus([100, 200, 58, 58, 6], 0.5, 10, 20, 800, 600)).to eq([129, 229])
          map.instance_variable_set(:@link_point, ['town.png', 300, 500])
          expect(map.focus(nil, 0.5, 10, 20, 800, 600)).to eq([410, 320])
        end

        it 'opens its menu at BATTLE when MENU is clicked there, and at MAP when it is clicked there' do
          map.instance_variable_set(:@menu_rev, 3)
          allow(map).to receive(:now).and_return(50.0)
          map.click('bmap_menu')
          expect(%i[@menu_from @menu_open @menu_rev].map { |v| map.instance_variable_get(v) }).to eq([:battle, true, 4])
          map.click('map_menu')
          expect(%i[@menu_from @menu_open @menu_rev].map { |v| map.instance_variable_get(v) }).to eq([nil, true, 5])
        end
      end
    end

    describe 'in a fixed formation' do
      let(:me) { spec.busy_model }

      def fixed(more = {}) = { size: 96, space: 100, rows: 1 }.merge(more)
      def foes(count, more = {}) = (1..count).map { |i| foe(i.to_s, { slot: i - 1 }.merge(more)) }
      def place(layers, id) = layers.find { |ly| ly[:key] == "tgt_#{id}" }.values_at(:x1, :y1)
      def stage(list, w: 700, h: 300, **more) = suite.l6_part_layers('battle', me.merge(battle: { list: list, hits: {}, names: true, health: 'numbers', fixed: fixed }.merge(more)), src, w, h)
      def clouds(layers) = layers.select { |ly| ly[:kind] == :image && !ly[:src].include?('/creatures') && ly[:h] > 30 }

      after { %i[@battle_slots @battle_fixed_drawn @battle_field].each { |v| suite.instance_variable_set(v, nil) } }

      it 'draws every creature one size, whatever their number: the size asked' do
        sizes = ->(count, **more) { pictures(stage(foes(count), w: 900, **more)).map { |ly| [ly[:w], ly[:h]] }.uniq }
        expect(sizes.(1)).to eq(sizes.(6))
        expect(sizes.(1).size).to eq(1)
        expect(suite.battle_fixed_drawn).to eq(96)
        expect(sizes.(1)[0][0]).to be_between(80, 96)
        expect(sizes.(1, fixed: fixed(size: 144))[0][0]).to be > sizes.(1)[0][0]
        free = ->(count) { pictures(drawn(foes(count), w: 900, h: 300)).map { |ly| ly[:h] }.max }
        expect(free.(1)).to be > free.(8) # (as they are sized to fill the part, the other formation)
      end

      it 'keeps each in its place while others die, leave and come' do
        all = stage(foes(4))
        fewer = stage(foes(4).values_at(0, 3))
        expect(place(fewer, '4')).to eq(place(all, '4'))
        expect(place(fewer, '1')).to eq(place(all, '1'))
        late = stage([*foes(4).values_at(0, 3), foe('9', slot: 1)])
        expect(place(late, '9')).to eq(place(all, '2')) # the place that came free
        moved = ->(list) { drawn(list).find { |ly| ly[:key] == 'tgt_4' }[:x1] }
        expect(moved.(foes(4).values_at(0, 3))).not_to eq(moved.(foes(4))) # (sized to fill the part, they close up)
      end

      it 'gives each the first free place, counted from you, and frees the place of one that died or left' do
        slots = ->(list) { suite.battle_slots(list).to_h { |cr| [cr[:id], cr[:slot]] } }
        expect(slots.([foe('a'), foe('b'), foe('c')])).to eq('a' => 0, 'b' => 1, 'c' => 2)
        expect(slots.([foe('a'), foe('c'), foe('d')])).to eq('a' => 0, 'c' => 2, 'd' => 1)
        expect(slots.([foe('a', dead: true), foe('c'), foe('e')])).to eq('a' => nil, 'c' => 2, 'e' => 0)
        expect(slots.([])).to eq({})
        expect(slots.([foe('z')])).to eq('z' => 0)
      end

      it 'starts at the side they face, the first one nearest you, with the hazards before them at that end' do
        xs = ->(layers) { %w[1 2 3].map { |id| place(layers, id)[0] } }
        right = stage(foes(3))
        left = stage(foes(3), face: 'left')
        expect(xs.(right)).to eq(xs.(right).sort.reverse)
        expect(xs.(right)[0]).to be > 700 - 110
        expect(xs.(left)).to eq(xs.(left).sort)
        expect(xs.(left)[0]).to be < 14
        expect(xs.(right).each_cons(2).map { |a, b| a - b }).to eq([96, 96]) # a place as wide as their size
        right = stage(foes(3), hazards: %w[web web cyclone])
        left = stage(foes(3), hazards: %w[web web cyclone], face: 'left')
        expect(clouds(right).size).to eq(2)
        expect(clouds(right).map { |ly| ly[:x] }.uniq.size).to eq(1) # a stack
        expect(clouds(right).map { |ly| ly[:x] }.min).to be >= xs.(right).max + 96 # at your end, past the first place
        expect(clouds(right).map { |ly| ly[:x] + ly[:w] }.max).to be > 700 - 110
        expect(clouds(left).map { |ly| ly[:x] + ly[:w] }.max).to be <= xs.(left).min
        expect(clouds(left).map { |ly| ly[:x] }.min).to be < 60
        expect(xs.(right).each_cons(2).map { |a, b| a - b }).to eq([96, 96]) # the creatures as without them, moved over
      end

      it 'fills outward from your doll when it shows, whichever way they are set to face' do
        allow(suite::BattleArt).to receive(:url) { |_, art, left: false| "/data/#{left ? 'creatures_left' : 'creatures'}/#{art}.png" }
        l = stage(foes(3), doll: { side: 'left', debuffs: true, buffs: true, bars: false, hurt: true }, face: 'right')
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }[:x]
        expect(place(l, '1')[0]).to be_between(line, line + 14)
        expect(place(l, '2')[0]).to be > place(l, '1')[0]
        expect(pictures(l).map { |ly| ly[:src] }).to all(include('creatures_left'))
        r = stage(foes(3), doll: { side: 'right', debuffs: true, buffs: true, bars: false, hurt: true }, face: 'left')
        line = r.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }[:x]
        expect(place(r, '1')[0]).to be_between(line - 110, line - 96)
        expect(place(r, '2')[0]).to be < place(r, '1')[0]
      end

      it 'overlaps them where the spacing is less than their size, the nearer one in front' do
        l = stage(foes(4), fixed: fixed(space: 50))
        xs = %w[1 2 3 4].map { |id| place(l, id)[0] }
        expect(xs.each_cons(2).map { |a, b| a - b }).to eq([48, 48, 48])
        pics = pictures(l)
        expect(pics.map { |ly| ly[:w] }.min).to be > 48
        expect(pics.map { |ly| ly[:x] }).to eq(pics.map { |ly| ly[:x] }.sort) # the farthest first, so the nearest is drawn last, over them
        expect(pics.map { |ly| ly[:x] + ly[:w] }.max).to be <= 700
        wide = stage(foes(4), fixed: fixed(space: 150))
        expect(%w[1 2].map { |id| place(wide, id)[0] }.reduce(:-)).to eq(144)
      end

      it 'stacks them in rows from the floor up, and in fewer where the part is too low for them' do
        l = stage(foes(5), fixed: fixed(rows: 2), h: 420)
        expect(place(l, '2')[0]).to eq(place(l, '1')[0])
        expect(place(l, '2')[1]).to be < place(l, '1')[1] - 96
        expect(place(l, '3')).to eq([place(l, '1')[0] - 96, place(l, '1')[1]])
        expect(place(l, '5')[1]).to eq(place(l, '1')[1])
        expect(pictures(l).map { |ly| ly[:y] }.min).to be >= suite.title_px
        low = stage(foes(5), fixed: fixed(rows: 2), h: 170)
        expect(%w[1 2 3].map { |id| place(low, id)[1] }.uniq.size).to eq(1)
        expect(suite.battle_fixed_drawn).to eq(96) # one row at the size asked, before two at less than half of it
        snug = stage(foes(5), fixed: fixed(rows: 2), h: 260)
        expect(place(snug, '2')[1]).to be < place(snug, '1')[1]
        expect(suite.battle_fixed_drawn).to be_between(48, 95)
        stage(foes(5), h: 110)
        expect(suite.battle_fixed_drawn).to be_between(16, 80) # lower than the size asked: the largest that fits
        stage(foes(5), h: 20)
        expect(suite.battle_fixed_drawn).to eq(16)
      end

      it 'says how many have no place, keeps the nearest, and never leaves a phylactery out' do
        l = stage(foes(9), w: 400)
        shown = l.count { |ly| ly[:key].to_s.start_with?('tgt_') }
        expect(shown).to be_between(2, 4)
        expect(words(l)).to include("+#{9 - shown} more creatures") # (by name, so it is not read as more of the players over it)
        expect(words(stage(foes(9), w: 400, fixed: fixed(size: 48), doll: { side: 'left', debuffs: true, buffs: true, hurt: true }, bars: nil))).to include(/\A\+\d+ more(?: creatures)?\z/)
        one = stage(foes(shown + 1), w: 400)
        expect(words(one)).to include('+1 more creature')
        tight = []
        suite.battle_fixed(tight, src, { fixed: fixed(size: 48, fit: false), names: true, health: 'numbers', hits: {} }, foes(9), [], { w: 70, h: 200, top: 14, px: 14, under: 33, used: 0 })
        expect(tight.filter_map { |ly| ly[:text] }).to include(/\A\+\d+ more\z/) # no room for the word
        expect(l.find { |ly| ly[:key] == 'tgt_1' }).not_to be_nil
        expect(l.find { |ly| ly[:key] == 'tgt_9' }).to be_nil
        spots, out = suite.battle_fixed_spots([*foes(3), foe('r', slot: 3, relic: true)], 2)
        expect(spots.map { |cr| cr[:id] }).to eq(%w[1 r])
        expect(out).to eq(2)
        spots, out = suite.battle_fixed_spots([foe('1', slot: 0), foe('9', slot: 7), foe('8')], 3)
        expect([spots.map { |cr| cr[:id] }, out]).to eq([%w[1 9 8], 0]) # one past the last place, and one with none yet, take the free ones
        spots, = suite.battle_fixed_spots([foe('1', slot: 2)], 4)
        expect(spots.map { |cr| cr && cr[:id] }).to eq([nil, nil, '1', nil]) # a place is not given up for a nearer one
      end

      it 'stays inside the part and under what a page holds, however many there are' do
        crowd = foes(60, statuses: %w[stunned prone], badges: %w[bolt.debuff down.posture], target: true)
        [[700, 300, fixed], [900, 500, fixed(rows: 4, space: 40, size: 48)], [300, 120, fixed(size: 240)], [60, 40, fixed]].each do |w, h, want|
          l = stage(crowd, w: w, h: h, fixed: want, hazards: %w[web])
          expect(l.size).to be <= suite::LAYER_LIMIT
          l.each do |ly|
            next expect([ly[:x1], ly[:y1]].min).to be >= 0 if ly[:kind] == :region

            expect([ly[:x], ly[:y]].min).to be >= 0
          end
        end
      end

      it 'sizes them to fill their rows when that is asked: as tall as a row has room for, whatever their number' do
        fill = lambda do |rows, count = 3, **more|
          stage(foes(count), fixed: fixed(rows: rows, fit: true, size: 48), w: 1400, h: 500, **more)
          suite.battle_fixed_drawn
        end
        one = fill.(1)
        two = fill.(2)
        expect(one).to eq(suite::BATTLE_FIXED_FILL) # a row as tall as the part: the most there is
        expect(two).to be_between(150, 230)
        expect(fill.(4)).to be_between(48, (two / 2) + 10)
        expect(fill.(2, 1)).to eq(fill.(2, 9)) # not by how many there are
        narrow = stage(foes(6), fixed: fixed(fit: true), w: 500, h: 500)
        expect(suite.battle_fixed_drawn).to eq((500 - 8) / suite::BATTLE_FIXED_COLS) # no wider than leaves four places side by side
        expect(suite::BATTLE_FIXED_COLS).to eq(4)
        expect(narrow.count { |ly| ly[:key].to_s.start_with?('tgt_') }).to eq(4)
        expect(words(narrow)).to include('+2 more creatures')
        stage(foes(6), fixed: fixed(fit: true), w: 500, h: 500, hazards: [])
        kept = suite.battle_fixed_drawn
        expect(kept).to eq(((500 * (1 - suite::BATTLE_HAZARDS)) - 12).floor / suite::BATTLE_FIXED_COLS) # the hazards keep their room, there or not
        full = stage(foes(6), fixed: fixed(fit: true), w: 500, h: 500, hazards: %w[web cloud cyclone fog swarm vine])
        expect(suite.battle_fixed_drawn).to eq(kept)
        expect(full.count { |ly| ly[:key].to_s.start_with?('tgt_') }).to eq(4) # and with all of them there, the four places still are
        stage(foes(3), fixed: fixed(fit: true, space: 50), w: 500, h: 500)
        expect(suite.battle_fixed_drawn).to be > (500 - 8) / suite::BATTLE_FIXED_COLS # closer together, larger ones fit
        stage(foes(3), fixed: fixed(fit: false, size: 48), w: 1400, h: 500)
        expect(suite.battle_fixed_drawn).to eq(48)
        rows = ->(l) { l.select { |ly| ly[:key].to_s.start_with?('tgt_') }.map { |ly| ly[:y2] }.uniq.size }
        expect(rows.(stage(foes(40), fixed: fixed(fit: true, rows: 4, size: 240), w: 1400, h: 500))).to eq(4) # the size asked for is nothing to them: the rows stay
        expect(rows.(stage(foes(40), fixed: fixed(fit: false, rows: 4, size: 240), w: 1400, h: 500))).to be < 4
        allow(suite).to receive(:text_mode?).and_return(true)
        stage(foes(3), fixed: fixed(fit: true), w: 1400, h: 500)
        expect(suite.battle_fixed_drawn).to eq(suite.row_px * 2) # as text they are lines, whatever is asked
      end

      it 'is as it was for the simple page, which lists them' do
        expect(words(stage(foes(3), whole: true))).to eq(words(drawn(foes(3), whole: true)))
      end

      it 'shows the percent alone where a place is too narrow for the numbers, then the bar alone' do
        says = ->(w) { [].tap { |l| suite.battle_health(l, 0, 0, w, 0.75, '450/600') }.filter_map { |ly| ly[:text] }.join }
        expect(says.(120)).to eq('450/600')
        expect(says.(34)).to eq('75%')
        expect(says.(12)).to eq('')
        expect(words(stage(foes(2), fixed: fixed(size: 48, space: 70))).join).to include('75%')
      end

      it 'lays the shadow and the target ring on the floor line, clear of the health bar under a large picture' do
        l = drawn([foe('1', target: true)], w: 900, h: 500)
        ring = l.find { |ly| ly[:kind] == :marker }
        bar = l.select { |ly| ly[:kind] == :rectangle && ly[:h] == suite.battle_bar_h }.map { |ly| ly[:y] }.min
        expect(ring[:h]).to be > 20
        expect(ring[:y] + ring[:h]).to be <= bar
      end

      describe 'as a setting' do
        let(:keys) { %w[battle-formation battle-fixed-size battle-fixed-space battle-fixed-rows battle-fixed-fit] }

        around do |example|
          was = keys.to_h { |k| [k, suite.settings[k]] }
          example.run
        ensure
          suite.settings.merge!(was)
        end

        before { allow(suite).to receive_messages(save_settings: nil, msg: nil) }

        it 'starts as it was: sized to fill the part' do
          expect(suite::DEFAULT_SETTINGS.values_at(*keys)).to eq(['dynamic', 96, 100, 1, true])
          suite.settings.merge!(keys.zip(['dynamic', 96, 100, 1, true]).to_h)
          state = suite.battle_state(shown, { list: [foe('1')] })
          expect(state).not_to have_key(:fixed)
          expect(state[:list][0]).not_to have_key(:slot)
        end

        it 'is picked from the right-click menu, with its size, its spacing and its rows in steps' do
          suite.dialog_handle([:dialog, :battle_set, 'battle-formation', 'fixed'])
          state = suite.battle_state(shown, { list: [foe('1'), foe('2')] })
          expect(state[:fixed]).to eq(size: 96, space: 100, rows: 1, fit: true)
          suite.dialog_handle([:dialog, :battle_set, 'battle-fixed-fit', false])
          expect(suite.battle_state(shown, { list: [] })[:fixed]).to include(fit: false)
          expect(state[:list].map { |cr| cr[:slot] }).to eq([0, 1])
          suite.dialog_handle([:dialog, :battle_set, 'battle-formation', 'square'])
          expect(suite.settings['battle-formation']).to eq('fixed')
          suite.dialog_handle([:dialog, :battle_fixed_step, 'size', 1])
          suite.dialog_handle([:dialog, :battle_fixed_step, 'space', -1])
          suite.dialog_handle([:dialog, :battle_fixed_step, 'rows', 1])
          suite.dialog_handle([:dialog, :battle_fixed_step, 'depth', 1])
          expect(suite.settings.values_at(*keys)).to eq(['fixed', 112, 90, 2, false])
          9.times { suite.dialog_handle([:dialog, :battle_fixed_step, 'rows', 1]) }
          30.times { suite.dialog_handle([:dialog, :battle_fixed_step, 'space', -1]) }
          30.times { suite.dialog_handle([:dialog, :battle_fixed_step, 'size', -1]) }
          expect(suite.settings.values_at(*keys)).to eq(['fixed', 48, 40, 4, false])
          suite.settings['battle-fixed-size'] = 9000
          expect(suite.battle_state(shown, { list: [] })[:fixed][:size]).to eq(240)
          suite.dialog_handle([:dialog, :battle_set, 'battle-formation', 'dynamic'])
          expect(suite.battle_state(shown, { list: [foe('1')] })[:list][0]).not_to have_key(:slot)
        end

        it 'steps a smaller size from the one that is seen, where the part has no room for the one asked' do
          suite.settings.merge!('battle-formation' => 'fixed', 'battle-fixed-size' => 200)
          suite.instance_variable_set(:@battle_fixed_drawn, 90)
          suite.dialog_handle([:dialog, :battle_fixed_step, 'size', -1])
          expect(suite.settings['battle-fixed-size']).to eq(80)
        end

        it 'has a menu of its own, whose steps wait for the fixed one' do
          press = lambda do |key|
            events = Queue.new
            tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
            suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
            tree = tb.build
            expect(tree.each.find { |c| c.props[:key] == 'battle-form-menu' }.props.values_at(:menu, :label).map(&:to_s)).to eq(['submenu', 'Creature formation'])
            btn = tree.each.find { |c| c.props[:key] == key }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
          end
          suite.settings.merge!(keys.zip(['dynamic', 96, 100, 1, false]).to_h)
          expect(press.('battle-form-dynamic')[0, 2]).to eq([true, false])
          expect(press.('battle-form-fixed')).to eq([false, false, 'Fixed: one size, and each keeps its place', %w[battle-formation fixed]])
          expect(%w[fit size-up size-down space-up space-down rows-up rows-down].map { |k| press.("battle-form-#{k}")[1] }).to all(be(true))
          suite.settings['battle-formation'] = 'fixed'
          expect(press.('battle-form-size-up')).to eq([false, false, 'Larger creatures (now 96 px)', ['size', 1]])
          expect(press.('battle-form-space-down')).to eq([false, false, 'Closer together (under 100% they overlap)', ['space', -1]])
          expect(press.('battle-form-rows-up')).to eq([false, false, 'More rows (now 1)', ['rows', 1]])
          expect(press.('battle-form-rows-down')[1]).to be(true) # one row is the fewest
          suite.instance_variable_set(:@battle_fixed_drawn, 60)
          expect(press.('battle-form-size-up')[1, 2]).to eq([true, 'Larger creatures (now 60 px: BATTLE has no room for more)'])
          expect(press.('battle-form-fit')).to eq([false, false, 'Creatures as large as their rows have room for', ['battle-fixed-fit', true]])
          suite.settings['battle-fixed-fit'] = true # they fill their rows: no size to step
          expect(press.('battle-form-fit')[0]).to be(true)
          expect(press.('battle-form-size-up')[1, 2]).to eq([true, 'Larger creatures (now 60 px: they fill their rows)'])
          expect(press.('battle-form-size-down')[1]).to be(true)
          expect(press.('battle-form-rows-up')[1]).to be(false)
          suite.instance_variable_set(:@battle_fixed_drawn, 200) # (larger than the size asked for, which is nothing to them)
          expect(press.('battle-form-size-up')[1, 2]).to eq([true, 'Larger creatures (now 200 px: they fill their rows)'])
        end

        it 'sketches the formation in its menu: you at the side they face, and a shape for every place the part has now' do
          name = ->(ly) { (ly[:mask] || ly[:src]).to_s }
          shapes = ->(pic, what) { pic.select { |ly| ly[:kind] == :image && name.(ly).include?(what) } }
          suite.settings.merge!(keys.zip(['fixed', 96, 100, 2, false]).to_h)
          places = stage(foes(60), w: 700, h: 420, fixed: fixed(rows: 2)).count { |ly| ly[:key].to_s.start_with?('tgt_') }
          pic = suite.battle_form_preview(src)
          own = shapes.(pic, 'status/creature')
          you = shapes.(pic, 'bodies/human_m')
          frame = pic.find { |ly| ly[:kind] == :rectangle && ly[:mode] == :stroke }
          boxes = pic.select { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill }
          expect(own.size).to eq(places)
          expect(own.map { |ly| ly[:y] }.uniq.size).to eq(2) # its two rows
          expect(you.size).to eq(1)
          expect(you[0][:x]).to be >= frame[:x] + frame[:w] # they face right: you are at the right, outside their room
          expect(you[0][:h]).to eq(you[0][:w] * 2)
          expect(boxes.size).to eq(own.size) # each in the box of its place, to scale
          expect(boxes.last[:x]).to eq(boxes.map { |ly| ly[:x] }.max) # the nearest to you drawn last, in front
          expect(boxes.map { |ly| ly[:w] }.uniq.size).to eq(1)
          expect(boxes.map { |ly| ly[:x] }.min).to be >= frame[:x]
          expect(boxes.map { |ly| ly[:y] + ly[:h] }.max).to be <= frame[:y] + frame[:h]
          expect(boxes[0][:w]).to be_within(2).of(suite.battle_fixed_drawn * frame[:w] / 700.0)
          expect(own.map { |ly| ly[:tint] }.uniq.size).to eq(2) # one from the next
          expect(pic.map { |ly| [ly[:x], ly[:y]] }.flatten.min).to be >= 0
          expect(pic.map { |ly| ly[:x] + ly[:w] }.max).to be <= suite::BATTLE_FORM_PIC[0]
          expect(pic.map { |ly| ly[:y] + ly[:h] }.max).to be <= suite::BATTLE_FORM_PIC[1]
          stage(foes(2), w: 300, h: 900, whole: true) # (every creature listed for the simple page is not the part)
          expect(suite.battle_form_preview(src)).to eq(pic)
          suite.settings['battle-fixed-fit'] = true # filling their rows, they are larger in it too
          filled = suite.battle_form_preview(src).select { |ly| ly[:kind] == :rectangle && ly[:mode] == :fill }
          expect(filled[0][:w]).to be > boxes[0][:w]
          expect(filled.size).to be < boxes.size
          suite.settings['battle-fixed-fit'] = false
          stage(foes(2), w: 700, h: 420, face: 'left')
          turned = suite.battle_form_preview(src)
          expect(shapes.(turned, 'bodies/human_m')[0][:x]).to be < shapes.(turned, 'status/creature').map { |ly| ly[:x] }.min
          suite.settings['battle-fixed-rows'] = 1
          expect(shapes.(suite.battle_form_preview(src), 'status/creature').map { |ly| ly[:y] }.uniq.size).to eq(1)
          suite.settings['battle-formation'] = 'dynamic'
          expect(shapes.(suite.battle_form_preview(src), 'status/creature').size).to eq(3)
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, Queue.new, ['battle'], {}, [], [], {}, nil, true, src, battle: suite.battle_state(shown, { list: [] }))
          sketch = tb.build.each.find { |c| c.props[:key] == 'battle-form-pic' }
          expect(sketch.props[:layers].size).to eq(8) # the frame, you, and three in their boxes
          expect(sketch.props.values_at(:width, :height)).to eq(suite::BATTLE_FORM_PIC)
          plain = suite.battle_form_preview({}) # no pictures: boxes
          expect(plain.map { |ly| ly[:kind] }.uniq).to eq([:rectangle])
          suite.instance_variable_set(:@battle_field, nil) # before BATTLE was ever drawn: a part of the usual size
          expect(suite.battle_form_preview(src).size).to eq(8)
        end

        it 'is in SETTINGS on the page of BATTLE, goes back with the part, and is not offered on the simple page' do
          expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include(*keys)
          pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], ([*sec[:fields]] + Array(sec[:more]).flat_map { |_, list, _| list }).map { |f| f[:key] }] }
          expect(pages['Battle']).to include(*keys)
          suite.settings.merge!(keys.zip(['fixed', 200, 50, 3, false]).to_h)
          suite.part_reset('battle')
          expect(suite.settings.values_at(*keys)).to eq(['dynamic', 96, 100, 1, true])
          menu = suite::SimpleMenu.new(suite::SIMPLE_MENU_SKIP)
          suite.style_menus(menu, Queue.new, %w[battle], {}, battle: { bars: 100 })
          expect(menu.items.map { |it| it[0] == :head ? it[1] : it[2] }.join(' ')).not_to match(/formation|Larger creatures|rows/i)
        end
      end
    end

    describe 'in the dynamic formation, where the creatures stand' do
      let(:keys) { %w[battle-justify] }

      around do |example|
        was = suite.settings.slice('battle-justify', 'battle-formation')
        example.run
      ensure
        suite.settings.merge!('battle-justify' => was['battle-justify'], 'battle-formation' => was['battle-formation'])
      end

      def spans(layers) = pictures(layers).map { |ly| [ly[:x], ly[:x] + ly[:w]] }

      it 'is the middle unless the left or the right is asked, as far from its edge at either' do
        middle = spans(drawn([foe('1'), foe('2')]))
        left = spans(drawn([foe('1'), foe('2')], justify: 'left'))
        right = spans(drawn([foe('1'), foe('2')], justify: 'right'))
        expect(spans(drawn([foe('1'), foe('2')], justify: 'center'))).to eq(middle)
        expect(middle[0][0] + middle[1][1]).to be_within(2).of(600) # the two of them about the middle
        expect(left[0][0]).to be < middle[0][0] - 100
        expect(right[1][1]).to be > middle[1][1] + 100
        expect(left[0][0]).to eq(600 - right[1][1]) # as near the left edge as the right edge
        expect(left.map { |a, b| b - a }).to eq(middle.map { |a, b| b - a }) # their size is the same
        expect(left[1][0] - left[0][0]).to eq(middle[1][0] - middle[0][0]) # and how far apart
        expect(left[0][0]).to be >= 0
        expect(right[1][1]).to be <= 600
      end

      it 'keeps the order: the first that came at the left, wherever they stand' do
        list = [foe('1'), foe('2', art: 'gigas_shield_maiden')]
        %w[left center right].each do |side|
          expect(pictures(drawn(list, justify: side)).map { |ly| ly[:src][/[a-z_-]+\.png/] }).to eq(%w[niveous_giant_warg.png gigas_shield-maiden.png]), side
        end
      end

      it 'stands clear of the hazards, which are at your end' do
        [%w[right right], %w[left left]].each do |face, side|
          layers = drawn([foe('1')], hazards: %w[web], face: face, justify: side)
          hazard = layers.find { |ly| ly[:kind] == :image && ly[:src].to_s.include?('web') }
          one = spans(layers).first
          expect(hazard).not_to be_nil
          face == 'right' ? expect(one[1]).to(be <= hazard[:x]) : expect(one[0]).to(be >= hazard[:x] + hazard[:w])
          free = spans(drawn([foe('1')], face: face, justify: side)).first
          expect(face == 'right' ? free[1] - one[1] : one[0] - free[0]).to be > 10 # (moved over for them)
        end
      end

      it 'changes nothing where they fill the part, and keeps a crowd inside it' do
        crowd = Array.new(15) { |i| foe(i.to_s) }
        all = %w[left center right].map { |side| spans(drawn(crowd, justify: side)) }
        expect(all.map(&:size).uniq.size).to eq(1)
        expect(all.flatten.min).to be >= 0
        expect(all.flatten.max).to be <= 600
        expect(all[0][0][0] - all[2][0][0]).to be_between(-(8 + crowd.size), 0) # (only what the places leave over)
      end

      it 'is read from its setting, for the dynamic formation alone' do
        look = ->(value, form = 'dynamic') { suite.settings.merge!('battle-justify' => value, 'battle-formation' => form) && suite.battle_state(shown, { list: [] })[:justify] }
        expect(look.('left')).to eq('left')
        expect(look.('right')).to eq('right')
        expect(look.('center')).to be_nil
        expect(look.('up')).to be_nil
        expect(look.(nil)).to be_nil
        expect(look.('left', 'fixed')).to be_nil # the fixed formation has places of its own
        expect(suite::DEFAULT_SETTINGS['battle-justify']).to eq('center')
        suite.settings['battle-justify'] = 'center'
        suite.dialog_handle([:dialog, :battle_set, 'battle-justify', 'right'])
        expect(suite.settings['battle-justify']).to eq('right')
        suite.dialog_handle([:dialog, :battle_set, 'battle-justify', 'top'])
        expect(suite.settings['battle-justify']).to eq('right')
      end

      it 'is three choices in the formation menu, which wait while the formation is fixed' do
        press = lambda do |key|
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          tree = tb.build
          inside = tree.each.find { |c| c.props[:key] == 'battle-form-menu' }.each.map { |c| c.props[:key] }
          btn = tree.each.find { |c| c.props[:key] == key }
          tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
          [inside.include?(key), btn.props[:indicator].to_s, btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
        end
        suite.settings.merge!('battle-formation' => 'dynamic', 'battle-justify' => 'center')
        expect(press.('battle-form-stand-left')).to eq([true, 'radio', false, false, 'Dynamic: they stand at the left', %w[battle-justify left]])
        expect(press.('battle-form-stand-center')).to eq([true, 'radio', true, false, 'Dynamic: they stand in the middle', %w[battle-justify center]])
        expect(press.('battle-form-stand-right')).to eq([true, 'radio', false, false, 'Dynamic: they stand at the right', %w[battle-justify right]])
        suite.settings['battle-justify'] = 'right'
        expect(press.('battle-form-stand-right')[2]).to be(true)
        expect(press.('battle-form-stand-center')[2]).to be(false)
        suite.settings['battle-justify'] = 'sideways' # a value LODE never wrote: the usual one is the one marked
        expect(press.('battle-form-stand-center')[2]).to be(true)
        suite.settings['battle-formation'] = 'fixed'
        expect(%w[left center right].map { |k| press.("battle-form-stand-#{k}")[3] }).to all(be(true))
      end

      it 'is in the sketch of the menu: the three of them at the side chosen' do
        xs = lambda do |side|
          suite.settings.merge!('battle-formation' => 'dynamic', 'battle-justify' => side)
          drawn([foe('1')])
          suite.battle_form_preview(src).select { |ly| ly[:kind] == :image && (ly[:mask] || ly[:src]).to_s.include?('status/creature') }.map { |ly| ly[:x] }.sort
        end
        left, middle, right = %w[left center right].map { |side| xs.(side) }
        expect([left, middle, right].map(&:size)).to eq([3, 3, 3])
        expect(left[0]).to be < middle[0]
        expect(middle[0]).to be < right[0]
        expect(left[2]).to be < right[2]
        expect(right[2] - right[0]).to be_within(1).of(left[2] - left[0]) # as close together
      end

      it 'is in SETTINGS on the page of BATTLE, goes back with the part, and is not offered on the simple page' do
        fields = suite.dialog_settings_fields.to_h { |f| [f[:key], f] }
        expect(fields['battle-justify'][:options].map { |o| o[:label] }).to eq(['At the left', 'In the middle', 'At the right'])
        pages = suite.settings_sections_grouped.to_h { |sec| [sec[:name], Array(sec[:more]).to_h { |name, list, _| [name, list.map { |f| f[:key] }] }] }
        expect(pages['Battle']['Formation']).to include('battle-justify')
        suite.settings['battle-justify'] = 'left'
        allow(suite).to receive(:msg)
        suite.part_reset('battle')
        expect(suite.settings['battle-justify']).to eq('center')
        expect('battle-form-stand-left').to match(suite::SIMPLE_MENU_SKIP)
      end
    end

    describe 'with your bars compact under the doll' do
      let(:chips) { [[:lum, 'LUM x2', true, 'Gift of Lumnis: Active (x2)'], [:fash, 'FASH', false, 'Fash: none'], [:rpa, 'RPA', false, 'RPA: off'], [:scroll, '50%', false, '50% exp scroll: none']] }
      let(:me) { spec.busy_model.merge(bonuses: [], wounds: {}) } # (the BARS part has its chips off: BATTLE's are its own)
      let(:t0) { 1_900_000_000_000 }
      let(:idle) { { hard: { secs: 0, step: 0, total: 0 }, cast: { secs: 0, step: 0, total: 0 } } }

      before { Thread.current[:lode_chip] = true }
      after { Thread.current[:lode_chip] = nil }

      def stage(w: 700, h: 400, side: 'left', **more)
        doll = { side: side, debuffs: true, buffs: true, bars: true, compact: true, hurt: true }
        suite.l6_part_layers('battle', me.merge(battle: { list: [foe('1'), foe('2')], hits: {}, names: true, health: 'numbers', bars: 100, doll: doll, rt: idle, chips: chips }.merge(more)), src, w, h)
      end

      def cells(layers) = layers.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('mine_') }.to_h { |ly| [ly[:key].sub('mine_', ''), ly] }
      def running(layers) = layers.select { |ly| ly[:kind] == :image && ly[:tint] == suite::BATTLE_RT_DIM }

      def validate(layers, w = 700, h = 400)
        tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true })
        tb.composite(key: 'battle', width: w, height: h, layers: layers)
        tb.build
      end

      it 'lays them out two a row under the doll and its buffs, with the roundtimes under a thin line' do
        l = stage
        at = cells(l)
        expect(at.keys).to eq(%w[health stamina mana spirit mind hard cast stance burden])
        rows = [%w[health stamina], %w[mana spirit], %w[hard cast], %w[stance burden]]
        rows.each { |a, b| expect([at[a][:y1], at[a][:x2]]).to eq([at[b][:y1], at[b][:x1] - 4]), a }
        expect(%w[health mana mind hard stance].map { |k| at[k][:x1] }.uniq.size).to eq(1)
        tops = %w[health mana mind hard stance].map { |k| at[k][:y1] }
        expect(tops.each_cons(2).map { |a, b| b - a }).to eq([16, 16, 16 + suite::BATTLE_COMPACT_LINE, 16])
        chip = l.select { |ly| ly[:key].to_s.start_with?('bonus_') }
        expect(chip.map { |ly| ly[:key] }).to eq(%w[bonus_lum bonus_fash bonus_rpa bonus_scroll])
        expect(chip.map { |ly| ly[:y1] }.uniq.size).to eq(1)
        expect(chip[0][:y1]).to be_between(at['mind'][:y1], at['mind'][:y2])
        expect(chip.map { |ly| ly[:x1] }.min).to be >= at['stamina'][:x1]
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }[:x]
        expect([*at.values, *chip].map { |ly| ly[:x2] }.max).to be <= line
        thin = l.find { |ly| ly[:kind] == :rectangle && ly[:h] == 1 && ly[:color] == suite::EDGE_DIM && ly[:w] > 100 }
        expect(thin[:y]).to be_between(at['mind'][:y2], at['hard'][:y1])
        body = l.find { |ly| ly[:kind] == :image && !ly[:tint] && !ly[:src].include?('/creatures') && ly[:h] > 60 }
        expect(at['health'][:y1]).to be >= body[:y] + body[:h] - 1
        expect(l.select { |ly| ly[:kind] == :region }.map { |ly| ly[:y2] }.max).to be <= 400
        expect(pictures(l).map { |ly| ly[:x] }.min).to be > line
      end

      it 'stands right under the doll, its gap under the doll\'s middle, and gives the width it has to spare to more columns of your buffs' do
        fx = (1..30).map { |i| { name: "Ward #{i}", icon: 'shield.buff', color: :buff, time: ' ', tip: "Ward #{i}" } }
        doll = { side: 'left', debuffs: true, buffs: true, bars: true, compact: true, hurt: true }
        stage = ->(more = {}) { suite.l6_part_layers('battle', me.merge(suite: me[:suite].merge(effects: fx), battle: { list: [foe('1')], hits: {}, bars: 100, doll: doll, rt: idle }.merge(more)), src, 700, 600) }
        l = stage.()
        good = l.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('bfb_') }
        body = l.find { |ly| ly[:kind] == :image && !ly[:tint] && !ly[:src].include?('/creatures') && ly[:h] > 60 }
        top = cells(l)['health'][:y1]
        expect(good.map { |ly| ly[:x1] }.uniq.size).to eq(2)
        few = suite.l6_part_layers('battle', me.merge(suite: me[:suite].merge(effects: fx.first(3)), battle: { list: [foe('1')], hits: {}, bars: 100, doll: doll, rt: idle }), src, 700, 600)
        expect(few.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('bfb_') }.map { |ly| ly[:x1] }.uniq.size).to eq(1) # a few stand one under the other, whatever room there is
        gap = (cells(l)['health'][:x2] + cells(l)['stamina'][:x1]) / 2.0
        expect(body[:x] + (body[:w] / 2.0)).to be_within(1.5).of(gap) # the feet are over the gap between the two bars a row
        wide = stage.(bars: 150) # larger bars are wider than the doll and its effects: more columns at each side
        expect(wide.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('bfb_') }.map { |ly| ly[:x1] }.uniq.size).to eq(4)
        feet = wide.find { |ly| ly[:kind] == :image && !ly[:tint] && !ly[:src].include?('/creatures') && ly[:h] > 60 }
        expect(feet[:x] + (feet[:w] / 2.0)).to be_within(1.5).of((cells(wide)['health'][:x2] + cells(wide)['stamina'][:x1]) / 2.0)
        expect(good.map { |ly| ly[:y2] }.max).to be <= top
        expect(top - (body[:y] + body[:h])).to be_between(-1, 6)
        expect(good.last[:label]).to start_with('+')
        allow(suite).to receive(:text_mode?).and_return(true) # text only: two lines of buffs over them at the most
        l = stage.()
        lines = l.select { |ly| ly[:kind] == :region && ly[:key].to_s.start_with?('bfb_') }
        expect(lines.map { |ly| ly[:y1] }.uniq.size).to eq(2)
        expect(lines.map { |ly| ly[:y2] }.max).to be <= cells(l)['health'][:y1]
      end

      it 'has bonus chips of its own: each on or off here, whatever the BARS part shows' do
        shown = ->(mine) { stage(chips: mine).select { |ly| ly[:key].to_s.start_with?('bonus_') }.map { |ly| ly[:key] } }
        expect(shown.(chips)).to eq(%w[bonus_lum bonus_fash bonus_rpa bonus_scroll])
        expect(shown.(chips.values_at(0, 3))).to eq(%w[bonus_lum bonus_scroll])
        expect(shown.([])).to eq([])
        expect(cells(stage(chips: []))['mind'].values_at(:x1, :y1)).to eq(cells(stage)['mind'].values_at(:x1, :y1))
        expect(suite::BATTLE_BAR_SHOWS.keys).to eq(%w[health mana stamina spirit stance burden mind lum fash rpa scroll])
        expect(suite::BATTLE_BAR_SHOWS.values.map(&:first)).to all(start_with('battle-bar-'))
      end

      it 'draws them as the BARS part does: its pictures, no names, each saying what it is on hover' do
        l = stage
        pics = l.select { |ly| ly[:kind] == :image }.map { |ly| ly[:src] }
        expect(pics).to include('/pics/bars/frame_health.png', '/pics/bars/frame_stamina.png', '/pics/bars/frame_mind.png', '/pics/bars/frame_hard.png', '/pics/bars/frame_cast.png', '/pics/bars/frame_burden.png')
        expect(pics.grep(/frame_/).size).to eq(9)
        expect(suite::Pictures.names('bars').keys).to include('frame_hard', 'frame_cast', 'fill_health', 'fill_mana')
        expect(words(l) & %w[HEALTH MANA STANCE HARD\ RT]).to eq([])
        expect(cells(l).transform_values { |ly| ly[:label] }).to include('health' => a_string_starting_with('Health: '), 'hard' => 'Roundtime: none now', 'cast' => 'Cast roundtime: none now',
                                                                         'burden' => a_string_starting_with('Encumbrance: '))
        expect(l.count { |ly| ly[:key].to_s.match?(/\Amine_\d/) }).to eq(0) # and none along the bottom as well
        expect { validate(l) }.not_to raise_error
      end

      it 'stands at the right with the doll there, and in the middle of a column wider than they are' do
        l = stage(side: 'right')
        line = l.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }[:x]
        expect(cells(l).values.map { |ly| ly[:x1] }.min).to be > line
        big = stage(w: 1200, h: 700, doll: { side: 'left', debuffs: true, buffs: true, bars: true, compact: true, hurt: true, size: 300 })
        line = big.find { |ly| ly[:kind] == :rectangle && ly[:w] == 1 && ly[:color] == suite::EDGE_DIM }[:x]
        at = cells(big)
        expect(at['health'][:x1]).to be_within(3).of(line - at['stamina'][:x2])
        expect(at['health'][:x1]).to be > 20
      end

      it 'runs a roundtime down by the clock of the browser: a step a second, the seconds in the bar' do
        l = stage(rt: idle.merge(hard: { clock: true, total: 5, start_ms: t0, end_ms: t0 + 5000 }))
        steps = running(l).select { |ly| ly[:src].include?('fill_health') }
        expect(steps.map { |ly| ly[:shown_until] }).to eq((1..5).map { |i| t0 + (i * 1000) })
        expect(steps.map { |ly| ly[:shown_from] }).to eq([nil, *(1..4).map { |i| t0 + (i * 1000) }])
        expect(steps.map { |ly| ly[:w] }).to eq(steps.map { |ly| ly[:w] }.sort.reverse)
        expect(steps.map { |ly| ly[:w] }.uniq.size).to eq(5)
        expect(steps.map { |ly| ly[:x] }.uniq.size).to be > 1 # squeezed toward its start, the icon's side
        expect(running(l).none? { |ly| ly[:src].include?('fill_mana') }).to be(true) # no cast roundtime
        secs = l.select { |ly| ly[:countdown] }
        expect(secs.map { |ly| [ly[:text], ly[:countdown], ly[:shown_until]] }.uniq).to eq([['5', { end: t0 + 5000 }, t0 + 5000]])
        edges = l.select { |ly| ly[:src].to_s.include?('/bars/edge') && ly[:shown_until] }
        expect(edges.map { |ly| ly[:shown_from] }).to eq((1..4).map { |i| t0 + (i * 1000) })
        expect(cells(l)['hard'][:label]).to eq('Roundtime: 5 seconds')
        expect { validate(l) }.not_to raise_error
        long = running(stage(rt: idle.merge(cast: { clock: true, total: 47, start_ms: t0, end_ms: t0 + 47_000 })))
        expect(long.size).to eq(suite::BATTLE_RT_STEPS)
        expect(long.last[:shown_until]).to eq(t0 + 47_000)
        expect(long.map { |ly| ly[:src] }.uniq).to eq(['/pics/bars/fill_mana.png'])
        one = stage(rt: idle.merge(hard: { clock: true, total: 1, start_ms: t0, end_ms: t0 + 1000 }))
        expect(running(one).map { |ly| [ly[:shown_from], ly[:shown_until]] }).to eq([[nil, t0 + 1000]])
        expect(cells(one)['hard'][:label]).to eq('Roundtime: 1 second')
      end

      it 'steps it with the page where the browser has no such clock, and is empty with none' do
        l = stage(rt: idle.merge(hard: { secs: 2, step: 20, total: 5 }))
        fill = running(l)
        expect(fill.size).to eq(1)
        expect(fill[0]).not_to include(:shown_until, :shown_from)
        expect(fill[0][:w]).to be_between(30, 50)
        expect(l.none? { |ly| ly[:countdown] }).to be(true)
        expect(cells(l)['hard'][:label]).to eq('Roundtime: 2 seconds left of 5')
        expect(running(stage)).to eq([])
        expect { validate(l) }.not_to raise_error
      end

      it 'has a place for each, so a bar that is off leaves its own empty, and a row of nothing is left out' do
        all = cells(stage)
        at = cells(stage(bars_off: %i[health]))
        expect(at.keys).not_to include('health')
        expect(at['stamina'].values_at(:x1, :y1)).to eq(all['stamina'].values_at(:x1, :y1))
        at = cells(stage(bars_off: %i[mana spirit]))
        expect(at['mind'][:y1]).to eq(all['mana'][:y1])
        at = cells(stage(rt: { hard: idle[:hard] })) # the ROUNDTIME part has the cast one off
        expect(at.keys).not_to include('cast')
        expect(at['hard'][:y1]).to eq(all['hard'][:y1])
        none = stage(bars_off: %i[health mana stamina spirit stance burden mind], rt: nil).then { |l| [cells(l), l.count { |ly| ly[:key].to_s.start_with?('bonus_') }] }
        expect(none).to eq([{}, 4])
        expect(cells(suite.l6_part_layers('battle', me.merge(bonuses: chips, battle: { list: [], hits: {}, bars: 100, rt: idle, doll: { side: 'left', bars: true, compact: true } }), src, 700, 400)).keys)
          .to eq(%w[health stamina mana spirit mind hard cast stance burden])
      end

      it 'is smaller in a narrow part, and goes along the bottom where it would be too small or too low' do
        wide = cells(stage)
        snug = cells(stage(w: 340))
        expect(snug['stamina'][:x2] - snug['health'][:x1]).to be < wide['stamina'][:x2] - wide['health'][:x1]
        expect(snug['stamina'][:x2]).to be <= 170
        [[280, 400], [700, 150]].each do |w, h|
          l = stage(w: w, h: h)
          expect(cells(l).keys).to all(match(/\A\d+\z/)), "#{w}x#{h}"
          expect(cells(l)).not_to be_empty, "#{w}x#{h}"
          expect(running(l)).to eq([])
          expect(l.none? { |ly| ly[:src].to_s.include?('frame_hard') }).to be(true)
        end
        larger = cells(stage(w: 1200, bars: 150))
        expect(larger['health'][:x2] - larger['health'][:x1]).to be > wide['health'][:x2] - wide['health'][:x1]
      end

      it 'is plain bars with their names in the text look, the roundtimes a name and the seconds' do
        allow(suite).to receive(:text_mode?).and_return(true)
        l = stage(rt: idle.merge(hard: { clock: true, total: 5, start_ms: t0, end_ms: t0 + 5000 }))
        expect(words(l)).to include('HEALTH', 'STAMINA', 'MIND', 'HARD RT', 'CAST RT', '5')
        expect(l.none? { |ly| ly[:src].to_s.include?('/bars/') }).to be(true)
        timed = l.select { |ly| ly[:text] == 'HARD RT' }.map { |ly| ly.values_at(:shown_from, :shown_until) }
        expect(timed).to contain_exactly([t0 + 5000, nil], [nil, t0 + 5000])
        expect(l.find { |ly| ly[:text] == '5' }).to include(countdown: { end: t0 + 5000 }, shown_until: t0 + 5000)
        expect(l.count { |ly| ly[:text] == 'CAST RT' }).to eq(1)
        expect { validate(l) }.not_to raise_error
      end

      describe 'as a setting' do
        let(:keys) { %w[battle-doll battle-bars battle-bars-place rt-cast battle-bar-lum battle-bar-fash bar-lum bar-fash battle-bar-rt] }

        around do |example|
          was = keys.to_h { |k| [k, suite.settings[k]] }
          example.run
        ensure
          suite.settings.merge!(was)
        end

        before do
          allow(suite).to receive_messages(save_settings: nil, msg: nil)
          stub_const('XMLData', double(roundtime_end: 0, cast_roundtime_end: 0, server_time_offset: 0, room_count: 1, game: 'GSIV'))
          allow(suite).to receive(:exp_bonuses).and_return(chips)
        end

        it 'reads the bonus chips by its own switches, which are in its menu, in SETTINGS and go back with the part' do
          suite.settings.merge!('battle-doll' => 'left', 'battle-bars' => true, 'battle-bars-place' => 'compact', 'battle-bar-lum' => true, 'battle-bar-fash' => false, 'bar-lum' => false, 'bar-fash' => true)
          expect(suite.battle_state(shown, { list: [] })[:chips].map(&:first)).to eq(%i[lum rpa scroll])
          expect(suite.bars_off).to include(:lum) # the BARS part's own, as it was
          suite.dialog_handle([:dialog, :battle_set, 'battle-bar-fash', true])
          suite.dialog_handle([:dialog, :battle_set, 'battle-bar-lum', false])
          expect(suite.battle_state(shown, { list: [] })[:chips].map(&:first)).to eq(%i[fash rpa scroll])
          expect(suite::DEFAULT_SETTINGS.values_at('battle-bar-lum', 'battle-bar-fash', 'battle-bar-rpa', 'battle-bar-scroll')).to eq([true, true, true, true])
          expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('battle-bar-lum', 'battle-bar-fash', 'battle-bar-rpa', 'battle-bar-scroll')
          events = Queue.new
          tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
          suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
          btn = tb.build.each.find { |c| c.props[:key] == 'battle-bar-lum' }
          expect(btn.props).to include(checked: false, label: 'LUM: Gift of Lumnis')
          suite.part_reset('battle')
          expect(suite.settings.values_at('battle-bar-lum', 'battle-bar-fash')).to eq([true, true])
          suite.settings.merge!('battle-doll' => 'left', 'battle-bars' => true, 'battle-bars-place' => 'doll')
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:chips) # plain bars have none
        end

        it 'leaves the two roundtime bars out by a switch of their own, which is in its menu, in SETTINGS and goes back with the part' do
          allow(suite).to receive(:battle_rt).and_return({ hard: { secs: 0 }, cast: { secs: 0 } })
          suite.settings.merge!('battle-doll' => 'left', 'battle-bars' => true, 'battle-bars-place' => 'compact', 'battle-bar-rt' => true)
          state = suite.battle_state(shown, { list: [] })
          expect(state[:rt].keys).to eq(%i[hard cast])
          with = suite.battle_compact_grid({}, state)
          expect(with.flatten).to include(:hard, :cast)
          expect(suite::DEFAULT_SETTINGS['battle-bar-rt']).to be(true)
          expect(suite.dialog_settings_fields.map { |f| f[:key] }).to include('battle-bar-rt')
          press = lambda do
            events = Queue.new
            tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
            suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
            btn = tb.build.each.find { |c| c.props[:key] == 'battle-bar-rt' }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [btn.props[:checked], btn.props[:label], events.pop(true)]
          end
          on, label, event = press.call
          expect([on, label]).to eq([true, 'Roundtime and cast roundtime (with the compact bars)'])
          expect(event.last(2)).to eq(['battle-bar-rt', false])
          suite.dialog_handle(event)
          expect(suite.settings['battle-bar-rt']).to be(false)
          expect(press.call.first).to be(false)
          state = suite.battle_state(shown, { list: [] })
          expect(state).not_to have_key(:rt)
          without = suite.battle_compact_grid({}, state)
          expect(without.flatten).not_to include(:hard, :cast)
          expect(without.sum(&:size)).to eq(with.sum(&:size) - 1) # one row fewer: the bars under the doll take less of it
          expect(state[:ring]).to eq(hard: { secs: 0 }, cast: { secs: 0 }) # the ring is its own switch
          suite.part_reset('battle')
          expect(suite.settings['battle-bar-rt']).to be(true)
        end

        it 'is one of the places of your bars, and reads the roundtimes only while it is the one' do
          allow(suite).to receive(:battle_rt).and_call_original
          suite.settings.merge!('battle-doll' => 'left', 'battle-bars' => true, 'rt-cast' => true)
          suite.dialog_handle([:dialog, :battle_set, 'battle-bars-place', 'compact'])
          state = suite.battle_state(shown, { list: [] })
          expect(state[:doll]).to include(bars: true, compact: true)
          expect(state[:rt].keys).to eq(%i[hard cast])
          expect(state[:rt][:hard]).to include(secs: 0)
          suite.settings['rt-cast'] = false
          expect(suite.battle_state(shown, { list: [] })[:rt].keys).to eq(%i[hard])
          [%w[battle-bars-place doll], %w[battle-bars-place bottom], ['battle-bars', false], %w[battle-doll off]].each do |key, value|
            was = suite.settings[key]
            suite.settings[key] = value
            expect(suite.battle_state(shown, { list: [] })).not_to have_key(:rt), key
            suite.settings[key] = was
          end
          allow(suite).to receive(:simple?).and_return(true)
          expect(suite.battle_state(shown, { list: [] })).not_to have_key(:rt)
        end

        it 'is in the menu of your bars and in SETTINGS, and waits for the doll' do
          allow(suite::BattleArt).to receive(:face_left)
          press = lambda do |key|
            events = Queue.new
            tb = Lich::WebUI::TreeBuilder.new(owner: Object.new, page_id: 'lode', title: 'LODE', root_props: { bare: true, theme: :dark, size: [1500, 900] })
            suite.style_menus(tb, events, ['battle'], {}, battle: suite.battle_state(shown, { list: [] }))
            btn = tb.build.each.find { |c| c.props[:key] == key }
            tb.instance_variable_get(:@bindings).find { |(cid, _), _| cid == btn.cid }.last.call
            [btn.props[:checked], btn.props[:disabled] == true, btn.props[:label], (events.pop(true).last(2) unless events.empty?)]
          end
          suite.settings.merge!('battle-doll' => 'off', 'battle-bars' => true, 'battle-bars-place' => 'bottom')
          expect(press.('battle-bars-compact')[0, 2]).to eq([false, true])
          suite.settings['battle-doll'] = 'right'
          expect(press.('battle-bars-compact')).to eq([false, false, 'Under your doll, compact (two a row, with roundtime)', %w[battle-bars-place compact]])
          suite.settings['battle-bars-place'] = 'compact'
          expect(press.('battle-bars-compact')[0]).to be(true)
          field = suite.dialog_settings_fields.find { |f| f[:key] == 'battle-bars-place' }
          expect(field.to_s).to include('compact')
        end
      end
    end

    it 'keeps the hazards small, however tall the part is: half of what they were' do
      sizes = ->(h) { drawn([foe('1')], w: 900, h: h, hazards: %w[web]).select { |ly| ly[:kind] == :image && ly[:src].to_s =~ /hazard/ }.map { |ly| ly[:h] } }
      expect(suite::BATTLE_HAZARD_MOST).to eq(64)
      expect(sizes.(200).max).to be < suite::BATTLE_HAZARD_MOST
      expect(sizes.(600).max).to eq(suite::BATTLE_HAZARD_MOST)
    end
  end

  describe 'hazards behind the story' do
    def model(names, mode: 'auto', hidden: true, **extra)
      m = spec.busy_model(**extra)
      v = m[:l6] || { rects: suite.l6_layout[0] }
      rects = v[:rects].dup
      hidden ? rects.delete('hazards') : (rects['hazards'] ||= [0, 0, 200, 60])
      m.merge(l6: v.merge(rects: rects), story_native: true, hazard_corner: { mode: mode, size: 180, strength: 50 },
              suite: m[:suite].merge(creatures: m[:suite][:creatures].merge(hazards: names)))
    end

    def drawn(m)
      tree, = [spec.build(m)].flatten(1)
      tree = tree.respond_to?(:build) ? tree.build : tree
      tree.each.to_a
    end

    def corner(m) = drawn(m).find { |c| c.cid.to_s.end_with?('l6h_story') }
    def marks(m) = drawn(m).find { |c| c.cid.to_s.end_with?('l6h_names') }&.props&.fetch(:layers)&.filter_map { |l| l[:text] }
    def pics(m) = corner(m)&.props&.fetch(:layers)&.select { |l| l[:kind].to_s == 'image' }

    it 'leaves them to BATTLE when that shows them, unless told both' do
      battle = { list: [], hits: {}, hazards: ['a frigid cyclone'] }
      expect(pics(model(['a frigid cyclone']).merge(battle: battle)).to_a).to eq([])
      expect(pics(model(['a frigid cyclone'], mode: 'both').merge(battle: battle)).size).to eq(1)
      expect(pics(model(['a frigid cyclone']).merge(battle: battle.except(:hazards))).size).to eq(1) # BATTLE without them
    end

    it 'is there while HAZARDS is hidden, and with it only when told' do
      expect(pics(model(['a frigid cyclone'])).size).to eq(1)
      expect(corner(model(['a frigid cyclone'], hidden: false))).to be_nil
      expect(pics(model(['a frigid cyclone'], hidden: false, mode: 'both')).size).to eq(1)
      expect(corner(model(['a frigid cyclone'], mode: 'off'))).to be_nil
      expect(corner(model([]))).to be_nil
    end

    it 'counts HAZARDS inside a module of your own as on the page' do
      m = model(['a frigid cyclone'])
      v = m[:l6]
      m = m.merge(l6: v.merge(rects: v[:rects].merge('cp_u0000a' => [0, 0, 200, 100]), panels: { 'cp_u0000a' => { parts: ['hazards'] } }, names: { 'cp_u0000a' => 'Mine' }))
      expect(corner(m)).to be_nil
    end

    it 'sits in the bottom right, is faint, and leaves the story window clear over it' do
      all = drawn(m = model(['a frigid cyclone']))
      x, y, w, h = m[:l6][:rects]['story']
      pic = pics(m).first
      expect(pic).to include(opacity: 0.5, w: 180, h: 180, x: w - 18 - 180, y: h - 184)
      story = all.find { |c| c.cid.to_s.end_with?('l6n_story') }
      expect(story.props[:background][:a]).to eq(0)
      expect(all.index { |c| c.cid.to_s.end_with?('l6h_story') }).to be < all.index(story)
      plain = drawn(model([])).find { |c| c.cid.to_s.end_with?('l6n_story') }
      expect(plain.props[:background][:a]).to eq(1)
      expect(plain.cid).to eq(story.cid)
    end

    it 'puts three side by side and counts the rest' do
      allow(suite::Pictures).to receive(:have?).and_return(true)
      m = model(['a frigid cyclone', 'a web', 'a vine', 'a sandstorm', 'a black void', 'a frigid cyclone'])
      got = pics(m)
      expect(got.map { |p| p[:src][%r{hazards/\w+}] }).to eq(%w[hazards/hazard_cyclone hazards/hazard_web hazards/hazard_vine])
      expect(got.map { |p| p[:x] }.each_cons(2)).to all(satisfy { |a, b| a - b == got[0][:w] })
      expect(marks(m)).to eq(%w[x2 +2])
    end

    it 'counts more of one name, and never merges two that share a picture' do
      m = model(['frigid cyclone', 'fire cloud', 'gas cloud', 'gas cloud'])
      expect(pics(m).size).to eq(3)
      expect(marks(m)).to eq(['x2'])
      expect(marks(model(['frigid cyclone']))).to be_nil
      allow(suite::Pictures).to receive(:have?).and_return(true)
      expect(pics(m).map { |p| p[:src][/hazard_\w+/] }).to eq(%w[hazard_cyclone hazard_fire_cloud hazard_gas_cloud])
      allow(suite::Pictures).to receive(:have?) { |_, name| !%w[hazard_fire_cloud hazard_gas_cloud].include?(name) }
      expect(pics(m).map { |p| p[:src][/hazard_\w+/] }).to eq(%w[hazard_cyclone hazard_cloud hazard_cloud])
      expect(suite.hazard_arts('cloud of acidic mist').first).to eq('hazard_acid_mist')
      expect(suite.hazard_arts('ominous cloud')).to eq(%w[hazard_fire_cloud hazard_cloud])
      ['churning cloud', 'dark cloud'].each { |n| expect(suite.hazard_arts(n)).to eq(['hazard_cloud']) }
      expect(suite.hazard_arts('putrid green cloud').first).to eq('hazard_acid_mist')
    end

    it 'has each name on its picture, whole at the end, until that is switched off' do
      m = model(['gas cloud', 'gas cloud', 'an unearthly silvery blue globe of light', 'a web', 'a vine'])
      named = m.merge(hazard_corner: m[:hazard_corner].merge(names: true))
      names = drawn(named).find { |c| c.cid.to_s.end_with?('l6h_names') }.props[:layers].select { |l| l[:text] }
      expect(names.map { |l| l[:text] }).to match(['gas cloud x2', a_string_ending_with('blue globe of light'), 'a web', '+1'])
      names.first(3).zip(pics(named)).each do |l, pic|
        expect([l[:x] >= pic[:x], l[:x] + l[:w] <= pic[:x] + pic[:w], l[:y]]).to eq([true, true, pic[:y]])
      end
      expect(names[3][:y]).to eq(names[2][:y] + suite.row_px)
      expect(marks(m)).to eq(%w[x2 +1])
      expect(suite.hazard_plate_name('an unearthly silvery blue globe', 2, 60)).to eq('globe x2')
      allow(suite).to receive(:save_settings)
      suite.dialog_handle([:dialog, :hazard_names, false])
      expect(suite.hazard_corner_state[:names]).to be(false)
      suite.dialog_handle([:dialog, :hazard_names, true])
      expect(suite.hazard_corner_state[:names]).to be(true)
    end

    it 'tests every hazard in the HAZARDS module too, each with its own picture' do
      names = suite.hazard_test_arts.map { |art| suite.hazard_test_name(art) }
      expect(names.map { |n| suite.hazard_arts(n).first }).to eq(suite.hazard_test_arts)
      m = model(['a web'], hidden: false)
      shown = lambda do |test|
        l = suite.l6_part_layers('hazards', m.merge(hazard_corner: m[:hazard_corner].merge(test: test)), spec.art.merge(pics: 'x/'), 400, 400)
        [l.filter_map { |x| x[:text] }, l.select { |x| x[:kind] == :image }.map { |x| x[:src][/hazard_\w+/] }]
      end
      text, images = shown.(true)
      expect(text).to include('HAZARDS 19', *names)
      expect(images).to match_array(suite.hazard_test_arts)
      expect(shown.(false)).to eq([['HAZARDS 1', 'a web'], ['hazard_web']])
    end

    it 'takes how solid the pictures are from 1 to 100 percent' do
      was = suite.settings['story-hazard-strength']
      { 1 => 1, 100 => 100, 0 => 1, 250 => 100 }.each do |set, want|
        suite.settings['story-hazard-strength'] = set
        expect(suite.hazard_corner_state[:strength]).to eq(want)
      end
      m = model(['a web'])
      expect(pics(m.merge(hazard_corner: m[:hazard_corner].merge(strength: 1))).first[:opacity]).to eq(0.01)
    ensure
      suite.settings['story-hazard-strength'] = was
    end

    it 'uses the gray pictures LODE made in grayscale' do
      allow(suite).to receive(:mono?).and_return(true)
      expect(suite.hazard_corner_image({ pics: '/pics/', prefix: '/data/' }, ['hazard_web'])).to eq(src: '/data/gray_hazards1/hazard_web.png')
      allow(suite).to receive(:mono?).and_return(false)
      expect(suite.hazard_corner_image({ pics: '/pics/', prefix: '/data/' }, ['hazard_web'])).to eq(src: '/pics/hazards/hazard_web.png')
    end

    it 'does the same in a story LODE draws itself, and shows no pictures as TEXT' do
      m = model(['a frigid cyclone']).merge(story_native: false)
      story = drawn(m).find { |c| c.cid.to_s.end_with?('l6p_story') }
      expect(story.props[:layers].index { |l| l[:kind].to_s == 'image' }).to eq(1)
      expect(corner(model(['a frigid cyclone']).merge(icons: 'text'))).to be_nil
    end

    it 'switches from the right click on HAZARDS, and in SETTINGS' do
      item = lambda do |mode|
        drawn(model([], hidden: false, mode: mode)).find { |c| c.props[:label] == 'Show in the story too' }
      end
      expect(item.('auto').props[:checked]).to be(false)
      expect(item.('both').props[:checked]).to be(true)
      allow(suite).to receive(:save_settings)
      suite.dialog_handle([:dialog, :hazard_both, true])
      expect(suite.hazard_corner_state[:mode]).to eq('both')
      suite.dialog_handle([:dialog, :hazard_both, false])
      expect(suite.hazard_corner_state).to eq(mode: 'auto', test: false, names: true, size: 180, strength: 50)
      section = suite.settings_sections_grouped.find { |s| s[:name] == 'Hazards' }
      expect(section[:fields].map { |f| f[:key] }).to eq(%w[story-hazards story-hazard-names story-hazard-size story-hazard-strength])
    end

    it 'tests every hazard at once, named, inside the story, and ends by itself' do
      [[1500, 900], [640, 480], [1920, 1080]].each do |win|
        m = model([], hidden: false, mode: 'both')
        m = m.merge(hazard_corner: m[:hazard_corner].merge(test: true))
        box = [win[0] * 0.5, win[1] * 0.4].map(&:to_i)
        l, names = suite.hazard_corner_layers(m, spec.art.merge(pics: 'x/'), *box, true)
        images = l.select { |x| x[:kind] == :image }
        expect(images.size).to eq(19)
        expect(names.filter_map { |x| x[:text] }.uniq.size).to eq(19)
        names.select { |x| x[:text] }.zip(images).each { |n, i| expect([n[:x] >= i[:x], n[:x] + n[:w] <= i[:x] + i[:w], n[:y] >= i[:y], n[:y] + n[:h] <= i[:y] + i[:h]]).to all(be(true)) }
        l += names
        expect(l.map { |i| i[:x] }.min).to be >= 0
        expect(l.map { |i| i[:y] }.min).to be >= 0
        expect(l.map { |i| i[:y] + i[:h] }.max).to be <= win[1] * 0.4
        expect(images.combination(2).none? { |a, b| (a[:x] - b[:x]).abs < a[:w] && (a[:y] - b[:y]).abs < a[:h] }).to be(true)
        expect(l.flat_map { |i| i.values_at(:x, :y, :w, :h) }).to all(be_an(Integer))
      end
      test = ->(m) { m.merge(hazard_corner: m[:hazard_corner].merge(test: true)) }
      expect(corner(test.(model([], hidden: false)))).to be_nil # only in HAZARDS, until told to show in the story too
      expect(corner(test.(model([], mode: 'off')))).to be_nil
      expect(pics(test.(model([]))).size).to eq(19)
      m = model([], hidden: false, mode: 'both')
      expect(pics(m.merge(hazard_corner: m[:hazard_corner].merge(test: true))).size).to eq(19)
      all = drawn(m.merge(hazard_corner: m[:hazard_corner].merge(test: true)))
      at = ->(key) { all.index { |c| c.cid.to_s.end_with?(key) } }
      expect([at.('l6h_story'), at.('l6n_story'), at.('l6h_names')]).to eq([at.('l6h_story'), at.('l6n_story'), at.('l6h_names')].sort)
      expect(all[at.('l6h_names')].placement).to include(pass_through: true) if all[0].respond_to?(:placement)
      expect(drawn(m).none? { |c| c.cid.to_s.end_with?('l6h_names') }).to be(true)
      suite.dialog_handle([:dialog, :hazard_test, true])
      expect(suite.hazard_corner_state[:test]).to be(true)
      allow(Time).to receive(:now).and_return(Time.now + 61)
      expect(suite.hazard_corner_state[:test]).to be(false)
    ensure
      suite.hazard_test_set(false)
    end

    it 'catches every hazard by name, and gives each a picture of its own or the warning sign' do
      ['cloud of acidic mist', 'gas cloud', 'gigantic sticky web', 'long thorny vine', 'windy vortex', 'swirling sandstorm', 'frigid cyclone',
       'large fiery tempest', 'black void', 'spiraling ghostly rift', 'chaotic spatial anomaly', 'unearthly silvery blue globe',
       'swirling sanguine orb', 'eerie crimson mist', 'pale hovering runestone', 'glimmering boltstone apparatus', 'whorled black metal bomb']
        .map { |n| [n, suite::HAZARD_ART.find { |rx, _| n.match?(rx) }&.last] }.tap do |found|
          expect(found.map(&:first)).to all(match(suite::HAZARD_RX))
          expect(found.map(&:last).compact.uniq.size).to eq(17)
        end
      ['dark fissure', 'swirling whirlpool', 'silver-shot ancient black runestone'].each { |n| expect(n).not_to match(suite::HAZARD_RX) }
      expect(suite::StatusArt.pick('hazard.hazard', slug: 'hazard_not_made')).to eq('hazard')
      kinds = { 'gas cloud' => 'gas_cloud', 'ominous cloud' => 'fire_cloud', 'fire cloud' => 'fire_cloud', 'churning cloud' => 'cloud', 'dark cloud' => 'cloud',
                'putrid green cloud' => 'acid_mist' }
      kinds.each { |n, art| expect(suite::HAZARD_ART.find { |rx, _| n.match?(rx) }.last).to eq("hazard_#{art}"), n }
      suite::HAZARD_ART.each { |_, art| expect(suite::Pictures.have?('status', art)).to be(true), art }
    end

    it 'draws hazards with a large picture while all fit, a small one when they do not, and none as text' do
      suite.apply_icon_sizes({})
      expect(suite.hazard_row_h(2, 100, 1)).to eq(34)
      expect(suite.hazard_row_h(4, 100, 1)).to eq(25)
      expect(suite.hazard_row_h(4, 50, 2)).to eq(25)
      expect(suite.hazard_row_h(30, 100, 1)).to eq(suite.row_px)
      draw = lambda do |names, src|
        suite.hazards_layers(l = [], src, { creatures: { hazards: names } }, 0, 2, w: 200, col_w: 200, scroll: 0, row_h: 34)
        l
      end
      names = ['frigid cyclone', 'a remarkably long name of a poisonous roiling cloud of acidic mist']
      l = draw.(names, { pics: '/p/' })
      expect(l.count { |y| y[:kind] == :image }).to eq(2)
      expect(l.select { |y| y[:kind] == :region }.map { |y| y[:label] }).to eq([names[1]]) # only the cut one needs its tip
      expect(draw.(names, {}).none? { |y| y[:kind] == :image }).to be(true)
      expect(draw.([], { pics: '/p/' }).none? { |y| y[:kind] == :image }).to be(true)
    end
  end
end
