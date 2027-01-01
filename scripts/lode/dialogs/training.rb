# Skill goals and the training windows.

module Lode
  # --- GOALS: skill goals and the training windows (1.46.0) ------------------
  # The quick link goals... opens this menu (the game's verb menu, drawn
  # with our own items). A pick is sent as if typed, so the typed commands
  # Saga takes (CMAN TRAIN, ASC TRAIN and the rest) open the same window.
  GOALS_MENU = [
    ['Skill goals (the trainer, in your browser)', 'goals', '1_goals'],
    ['Combat maneuvers...', 'cman train', '2_training'],
    ['Armor specializations...', 'armor train', '2_training'],
    ['Shield specializations...', 'shield train', '2_training'],
    ['Feats...', 'feat train', '2_training'],
    ['Weapon techniques...', 'weapon train', '2_training'],
    ['Ascension abilities...', 'ascension train', '2_training']
  ].freeze
  TRAIN_CMD = /\A(cman|armor|shield|feat|weapon|asc(?:e(?:n(?:s(?:i(?:o(?:n)?)?)?)?)?)?)\s+train\s*\z/i
  GOALS_CMD = /\Agoals\s*\z/i
  # [what the game calls them, whether they spend points, whether you train them]
  TRAINING_INFO = {
    'cman' => ['Combat Maneuvers', true, true], 'armor' => ['Armor Specializations', true, true],
    'shield' => ['Shield Specializations', true, true], 'feat' => ['Feats', false, true],
    'weapon' => ['Weapon Techniques', false, false], 'ascension' => ['Ascension Abilities', true, true]
  }.freeze
  # A list row (LIST and INFO): name (cut to 20 letters), mnemonic, ranks/max, type, category and subcategory.
  TRAIN_ROW = %r{^\s{2}(\S.*?)\s+([a-z]\S*)\s+(\d+)/(\d+)\s+(Martial Stance|Area of Effect|\S+)(?:\s+(\S.*?))?\s*$}
  TRAIN_START = /, the following .+ are available:|, your .+ are as follows:|^Available .+ Points:|^Unknown option|^You (?:do not|don't|have no|haven't)/i
  # The game's own question before a rank is learned or unlearned, and the
  # answer it asks for (sent as it asks, never made up).
  TRAIN_QUOTE = /You have chosen to (un)?learn rank (\d+) in (.+?) (?:at a cost of|to regain) (\d+) /i
  TRAIN_CONFIRM = /\b((?:CMAN|ARMOR|SHIELD|FEAT|WEAPON|ASCENSION) (?:UN)?LEARN CONFIRM)\b/
  TRAIN_DONE = /\AYou have now achieved rank \d+ of |\AYou decide to unlearn rank \d+ of |\byou (?:have )?(?:now )?(?:un)?learned\b/i
  # A line that is the game answering a training command (not the room).
  TRAIN_TALK = /<preset id=["'](?:speech|whisper|thought)["']>|<pushStream id=["'](?:thoughts|talk|whisper|lnet|speech)["']/i
  TRAIN_RELEVANT = /learn|rank|points?\b|confirm|option|train|feat|maneuver|speciali[sz]ation|technique|abilit|cannot|can't|enough/i
  TRAINING_STALE = 300 # seconds before a tab asks the game again
  TRAINING_PLANS_MAX = 40
  # Training points per rank: GSWiki's tables (the same for every profession
  # since 2021's PSM3), checked against the game's own quotes. 0 is a rank
  # that comes with another (Cheapshots' set). [costs, what it needs, [[mnemonic, rank]] of those here].
  # Ascension's common abilities cost a point a rank for ranks 1 to 5, two
  # for 6 to 10, and so on (training_cost); its Elite ones are listed, nil
  # for those that follow the same rule. What the game quotes wins.
  TRAINING_COSTS = {
    'cman'      => {
      'acrobatsleap' => [[10]],
      'asp'          => [[3, 6, 9]],
      'bearhug'      => [[2, 4, 6, 8, 10]],
      'berserk'      => [[2, 3, 4, 5, 6], "Warrior Guild"],
      'blockspec'    => [[4, 8, 12]],
      'bullrush'     => [[2, 4, 6, 8, 10]],
      'burst'        => [[2, 4, 6, 8, 10]],
      'cdefense'     => [[2, 3, 4, 5, 6]],
      'cheapshots'   => [[2, 4, 6, 8, 10], "Rogue Guild"],
      'cmovement'    => [[2, 3, 4, 5, 6]],
      'coupdegrace'  => [[2, 4, 6, 8, 10]],
      'cpress'       => [[2, 4, 6, 8, 10]],
      'cutthroat'    => [[2, 4, 6, 8, 10]],
      'dervish'      => [[3, 6, 9]],
      'dirtkick'     => [[2, 4, 6, 8, 10]],
      'disarm'       => [[2, 4, 6, 8, 10], "Warrior Guild"],
      'dislodge'     => [[2, 4, 6, 8, 10]],
      'divert'       => [[2, 3, 4, 5, 6], "Rogue Guild"],
      'duckandweave' => [[3, 6, 9]],
      'evadespec'    => [[4, 8, 12]],
      'eviscerate'   => [[2, 4, 6, 8, 10]],
      'executioner'  => [[3, 6, 9], "two-handed weapon or two-handed polearm"],
      'exsanguinate' => [[2, 4, 6, 8, 10]],
      'eyepoke'      => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 4; Rogue Guild", [["cheapshots", 4]]],
      'feint'        => [[2, 4, 6, 8, 10], "Warrior Guild"],
      'flurry'       => [[3, 6, 9]],
      'focus'        => [[2, 4, 6, 8, 10]],
      'footstomp'    => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 1; Rogue Guild", [["cheapshots", 1]]],
      'garrote'      => [[2, 4, 6, 8, 10], "garrote-type item"],
      'gkick'        => [[2, 4, 6, 8, 10]],
      'grapplespec'  => [[2, 4, 6, 8, 10], "only one of Punch/Kick/Grapple Specialization"],
      'griffin'      => [[3, 6, 9], "Warrior Guild War Cries training"],
      'hamstring'    => [[2, 4, 6, 8, 10], "slashing one-handed (non two-handed) weapon"],
      'haymaker'     => [[2, 4, 6, 8, 10], "empty right hand or brawling weapon"],
      'headbutt'     => [[2, 4, 6, 8, 10]],
      'iharmony'     => [[3, 6, 9]],
      'ipower'       => [[2, 4, 6, 8, 10]],
      'kickspec'     => [[2, 4, 6, 8, 10], "only one of Punch/Kick/Grapple Specialization"],
      'kifocus'      => [[3, 6, 9]],
      'kneebash'     => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 3; Rogue Guild", [["cheapshots", 3]]],
      'krynch'       => [[3, 6, 9]],
      'leapattack'   => [[10], "Acrobat's Leap rank 1", [["acrobatsleap", 1]]],
      'mblow'        => [[2, 4, 6, 8, 10], "polearms cannot be used"],
      'mobility'     => [[10]],
      'mongoose'     => [[3, 6, 9], "weapon suitable for retaliatory attack or empty hand"],
      'mug'          => [[2, 4, 6, 8, 10]],
      'nosetweak'    => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 2; Rogue Guild", [["cheapshots", 2]]],
      'parryspec'    => [[4, 8, 12], "only one of Block/Evade/Parry Specialization"],
      'precision'    => [[4, 6]],
      'predator'     => [[3, 6, 9], "melee weapon with base speed 3 or less"],
      'punchspec'    => [[2, 4, 6, 8, 10], "only one of Punch/Kick/Grapple Specialization"],
      'retreat'      => [[2, 4, 6, 8, 10]],
      'sattack'      => [[2, 4, 6, 8, 10], "Warrior Guild"],
      'sbash'        => [[2, 4, 6, 8, 10]],
      'sblow'        => [[2, 4, 6, 8, 10], "no small weapons, closed fist, or two-weapon combat"],
      'scleave'      => [[2, 4, 6, 8, 10], "ensorcelled or anti-magic weapon"],
      'shroud'       => [[2, 4, 6, 8, 10], "Dirtkick rank 3", [["dirtkick", 3]]],
      'sidebyside'   => [[2, 4, 6, 8, 10], "Combat Movement rank 2", [["cmovement", 2]]],
      'slipperymind' => [[3, 6, 9]],
      'sparry'       => [[10], "Parry Specialization rank 2", [["parryspec", 2]]],
      'spikefocus'   => [[4, 8]],
      'spunch'       => [[2, 4, 6, 8, 10]],
      'stance'       => [[4, 8], "Warrior Guild"],
      'sthieve'      => [[2, 4, 6, 8, 10], "ensorcelled or anti-magic weapon"],
      'stunman'      => [[2, 4, 6, 8, 10], "being stunned; Rogue Guild"],
      'subdue'       => [[2, 4, 6, 8, 10], "Rogue Guild"],
      'sunder'       => [[2, 4, 6, 8, 10], "weapon able to sunder a shield (not rapier, whip, dagger, polearm, or brawling)"],
      'surge'        => [[2, 4, 6, 8, 10]],
      'sweep'        => [[2, 4, 6, 8, 10], "Rogue Guild"],
      'swiftkick'    => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 5; Rogue Guild", [["cheapshots", 5]]],
      'tackle'       => [[2, 4, 6, 8, 10], "Warrior Guild"],
      'tainted'      => [[20], "fully bonded weapon (Weapon Bonding or Holy Weapon)"],
      'templeshot'   => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 2; Rogue Guild", [["cheapshots", 2]]],
      'throatchop'   => [[0, 0, 0, 0, 0], "granted by Cheapshots rank 4; Rogue Guild", [["cheapshots", 4]]],
      'toughness'    => [[6, 8, 10]],
      'trip'         => [[2, 4, 6, 8, 10], "two-handed polearm or staff with 15 ranks in the relevant skill"],
      'truestrike'   => [[2, 4, 6, 8, 10]],
      'unarmedspec'  => [[6]],
      'vaultkick'    => [[2, 4, 6, 8, 10]],
      'wspec'        => [[2, 4, 6, 8, 10], "a weapon type to specialize in"],
    },
    'armor'     => {
      'blessing'      => [[10, 15, 20, 25, 30]],
      'casting'       => [[10, 15, 20, 25, 30]],
      'crush'         => [[10, 15, 20, 25, 30], "Warrior Guild specialized armor fittings"],
      'evasion'       => [[10, 15, 20, 25, 30]],
      'fluidity'      => [[10, 15, 20, 25, 30]],
      'puncture'      => [[10, 15, 20, 25, 30], "Warrior Guild specialized armor fittings"],
      'reinforcement' => [[10, 15, 20, 25, 30]],
      'slash'         => [[10, 15, 20, 25, 30], "Warrior Guild specialized armor fittings"],
      'spikemastery'  => [[10, 20], "Spike Focus rank 2"],
      'stealth'       => [[10, 15, 20, 25, 30]],
      'support'       => [[10, 15, 20, 25, 30]],
    },
    'shield'    => {
      'bash'            => [[2, 4, 6, 8, 10]],
      'blockelements'   => [[6, 12, 18]],
      'brawler'         => [[6, 8, 10, 12, 14], "Any Shield Focus rank 3"],
      'bulwark'         => [[6, 12, 18], "Prop Up rank 2; large or tower shield with 3 ranks Shield Focus; Warrior only", [["prop", 2]]],
      'charge'          => [[2, 4, 6, 8, 10]],
      'deflectelements' => [[6, 12, 18]],
      'deflectmagic'    => [[6, 12, 18], "Any Shield Focus rank 3; Spell Block rank 1", [["spellblock", 1]]],
      'deflectmissiles' => [[6, 12, 18], "Any Shield Focus rank 3"],
      'dpresence'       => [[3, 6, 9], "Disarm Weapon rank 2 (or guild rank 20)"],
      'forward'         => [[4, 8, 12]],
      'gmastery'        => [[6, 12, 18]],
      'lfocus'          => [[4, 6, 8, 10, 12], "large shield"],
      'mfocus'          => [[4, 6, 8, 10, 12], "medium shield"],
      'mind'            => [[4, 8, 12], "Spell Block rank 2; ensorcelled or anti-magic shield", [["spellblock", 2]]],
      'phalanx'         => [[2, 4, 6, 8, 10], "group with at least two Phalanx-trained members"],
      'pin'             => [[2, 4, 6, 8, 10], "Shield Bash rank 2", [["bash", 2]]],
      'prop'            => [[6, 12, 18], "Large or Tower Shield Focus rank 3"],
      'push'            => [[2, 4, 6, 8, 10], "Shield Bash rank 2", [["bash", 2]]],
      'pwall'           => [[4, 6], "Tower Shield Focus rank 3; tower shield", [["tfocus", 3]]],
      'resolve'         => [[3, 6, 9], "Tower Shield Focus rank 3; tower shield", [["tfocus", 3]]],
      'riposte'         => [[4, 8, 12], "Shield Bash rank 2", [["bash", 2]]],
      'sfocus'          => [[4, 6, 8, 10, 12], "small shield"],
      'spellblock'      => [[10], "Any Shield Focus rank 3; ensorcelled or anti-magic shield"],
      'spikemastery'    => [[8, 12], "Spike Focus rank 2; spiked shield"],
      'steady'          => [[4, 6], "Stun Maneuvers rank 2 (or guild rank 20)"],
      'strike'          => [[2, 4, 6, 8, 10], "Shield Bash rank 2", [["bash", 2]]],
      'strikemastery'   => [[30], "Shield Strike rank 3 and 30 ranks Multi-Opponent Combat", [["strike", 3]]],
      'swiftness'       => [[6, 12, 18], "Small or Medium Shield Focus rank 3; small or medium shield"],
      'tfocus'          => [[4, 6, 8, 10, 12], "tower shield"],
      'throw'           => [[2, 4, 6, 8, 10]],
      'tortoise'        => [[3, 6, 9], "Block Specialization rank 2"],
      'trample'         => [[2, 4, 6, 8, 10]],
    },
    'ascension' => {
      'accessorize'     => [[5], 'Eldritch Charge rank 25', [['eldritchcharge', 25]]],
      'arcanearcher'    => [[5, 10, 15], 'Elemental Arrows rank 5', [['elemarrows', 5]]],
      'arcanecollector' => [nil, 'Magic Item Use rank 20', [['magicitemuse', 20]]],
      'arcanepercept'   => [[5], 'Arcane Collector rank 5, Arcane Scribe rank 5 and Perception rank 20',
                            [['arcanecollector', 5], ['arcanescribe', 5], ['perception', 20]]],
      'arcanescribe'    => [nil, 'Arcane Symbols rank 20', [['arcanesymbols', 20]]],
      'bowspec'         => [nil, 'Ranged Weapons rank 20', [['rangedweapons', 20]]],
      'eldritchcharge'  => [nil, 'Arcane Collector rank 25 and Arcane Scribe rank 25', [['arcanecollector', 25], ['arcanescribe', 25]]],
      'elemarrows'      => [[2, 4, 6, 8, 10], 'Bow Specialization rank 10', [['bowspec', 10]]],
      'facetedattune'   => [[15, 25, 35], 'Greater Mystic Thread rank 5', [['greaterthread', 5]]],
      'greaterthread'   => [nil, 'Mystic Thread rank 25', [['mysticthread', 25]]],
      'kaistouch'       => [[1, 1, 2, 2, 3, 3, 4, 4, 5, 5], 'Brawling rank 20 and Voln Mastery', [['brawling', 20]]],
      'mysticthread'    => [nil, 'Effective Accessorization rank 1', [['accessorize', 1]]],
      'scrollsurge'     => [nil, 'Arcane Scribe rank 25', [['arcanescribe', 25]]],
      'trandest'        => [[10, 20, 30, 40, 50, 50, 50, 50, 50, 50], '150 points spent on common abilities'],
      'trinketsurge'    => [nil, 'Arcane Collector rank 25', [['arcanecollector', 25]]],
      'volnascendant'   => [nil, "Kai's Touch rank 10", [['kaistouch', 10]]],
      'volnavenger'     => [nil, 'Grizzled Voln Ascendant rank 20', [['volnascendant', 20]]],
    },
  }.freeze
  def self.training_data = (@training ||= {})
  def self.training_verb(i = @dialog && @dialog[:tab]) = TRAINING_SYSTEMS[i.to_i.clamp(0, TRAINING_SYSTEMS.size - 1)][0]

  # A typed CMAN TRAIN (or a GOALS menu pick): the window, on that system's tab.
  def self.training_request(text)
    verb = text[TRAIN_CMD, 1].to_s.downcase
    verb = 'ascension' if verb.start_with?('asc')
    events = @macro_events
    return msg('The training windows open in the suite: start ;lode first.') unless events

    events << [:dialog, :train_open, verb]
  end

  def self.training_open(verb)
    i = TRAINING_SYSTEMS.index { |v, _| v == verb } || 0
    dialog_open('training') unless @dialog && @dialog[:kind] == 'training'
    d = @dialog
    return unless d && d[:kind] == 'training'

    training_tab(i)
  end

  def self.training_tab(i)
    d = @dialog
    d[:tab] = i.to_i.clamp(0, TRAINING_SYSTEMS.size - 1)
    d[:sel] = d[:tsort] = nil
    d[:prompt] = nil
    d[:ed] += 1
    d[:tkey] += 1
    training_load(training_verb(d[:tab]))
  end

  # The game's list for one system, quietly (the story does not show it),
  # on a thread of its own; the window shows it when it comes.
  def self.training_load(verb, force: false)
    cur = training_data[verb]
    return if cur && cur['state'] == :loading
    return if !force && cur && cur['state'] == :ready && l6_now - cur['at'].to_f < TRAINING_STALE
    return if training_running?

    training_data[verb] = (cur || {}).merge('state' => :loading, 'error' => nil)
    Thread.new do
      training_data[verb] = training_read(verb).merge('at' => l6_now)
    rescue StandardError => e
      training_data[verb] = (cur || {}).merge('state' => :failed, 'error' => e.message, 'at' => l6_now)
    end
  end

  def self.training_ask(command)
    raise 'not while the character manager is open' if LodeCharManager.open?

    Lich::Util.issue_command(command, TRAIN_START, /<prompt/, include_end: false, timeout: 6, silent: true, usexml: false, quiet: true)
  end

  def self.training_read(verb)
    rows = training_rows(training_ask("#{verb} list prof"))
    rows = training_rows(training_ask("#{verb} list all")) if rows.empty?
    raise 'no list came back' if rows.empty?

    pts, unl, name = TRAINING_INFO[verb][1] ? training_points(training_ask("#{verb} info")) : []
    { 'state' => :ready, 'rows' => rows, 'points' => pts, 'unlearning' => unl, 'pname' => name }
  end

  def self.training_rows(lines)
    Array(lines).filter_map do |l|
      m = TRAIN_ROW.match(training_unescape(l))
      next unless m

      cat, sub = m[6].to_s.split(/\s{2,}/, 2)
      { 'name' => m[1].strip, 'mn' => m[2], 'ranks' => m[3].to_i, 'max' => m[4].to_i, 'type' => m[5], 'cat' => cat.to_s.strip,
        'sub' => sub.to_s.strip }
    end.uniq { |r| r['mn'] }
  end

  def self.training_unescape(line)
    line.to_s.gsub("&apos;", "'").gsub("&quot;", "\"").gsub("&lt;", "<").gsub("&gt;", ">").gsub("&amp;", "&")
  end

  # [points to spend, points coming back from unlearning, what the game calls them]
  def self.training_points(lines)
    pts = unl = name = nil
    Array(lines).each do |l|
      if (m = l.to_s.match(/^\s*Available (.+?) Points:\s*(\d+)/i))
        name = m[1]
        pts = m[2].to_i
      elsif (m = l.to_s.match(/^\s*Unlearning .+? Points:\s*(\d+)/i))
        unl = m[1].to_i
      end
    end
    [pts, unl, name]
  end

  # A rank's cost: what the game quoted for it before, else the table, else
  # Ascension's rule for its common abilities; nil when not known.
  def self.training_cost(verb, row, rank)
    seen = settings.dig('training-seen', verb, row['mn'], rank.to_s)
    return seen.to_i if seen.is_a?(Integer) || seen.to_s.match?(/\A\d+\z/)
    return nil unless TRAINING_INFO[verb][1]

    listed = TRAINING_COSTS.dig(verb, row['mn'])
    return (rank + 4) / 5 if verb == 'ascension' && (listed ? listed[0].nil? : row['cat'].to_s.casecmp?('Common'))

    Array(listed && listed[0])[rank - 1]
  end

  # Every rank up to that one, the ones you have too (+? when one's price is not known).
  def self.training_total(verb, row, rank)
    costs = (1..rank).map { |k| training_cost(verb, row, k) }
    "#{costs.compact.sum}#{'+?' if costs.any?(&:nil?)}"
  end

  def self.training_seen(verb, mn, rank, cost)
    seen = settings['training-seen'].is_a?(Hash) ? settings['training-seen'] : {}
    by = (seen[verb] ||= {})
    (by[mn] ||= {})[rank.to_s] = cost.to_i
    settings['training-seen'] = seen
  end

  def self.training_needs(verb, mn) = TRAINING_COSTS.dig(verb, mn, 1)
  def self.training_prereqs(verb, mn) = Array(TRAINING_COSTS.dig(verb, mn, 2))

  # A rank that comes with another (no points, nothing to train) or a
  # system the game grants on its own.
  def self.training_fixed?(verb, row)
    return true unless TRAINING_INFO[verb][2]

    costs = TRAINING_COSTS.dig(verb, row['mn'], 0)
    costs.is_a?(Array) && !costs.empty? && costs.all?(&:zero?)
  end

  # The plan for one system: the ranks to unlearn and learn, in the order
  # they go to the game (dependents give theirs up first; what another
  # needs is learned first), what it costs and what it leaves unmet.
  def self.training_plan(verb, rows, goals)
    by = rows.to_h { |r| [r['mn'], r] }
    goal = ->(mn) { (goals[mn] || by[mn]['ranks']).to_i.clamp(0, by[mn]['max']) }
    depth = {}
    deep = lambda do |mn, seen = []|
      depth[mn] ||= seen.include?(mn) ? 0 : 1 + (training_prereqs(verb, mn).map { |p, _| by[p] ? deep.(p, seen + [mn]) : 0 }.max || 0)
    end
    learn = []
    unlearn = []
    rows.each_with_index do |r, i|
      next if training_fixed?(verb, r)

      g = goal.(r['mn'])
      if g > r['ranks']
        (r['ranks'] + 1..g).each { |k| learn << [r, k, training_cost(verb, r, k), deep.(r['mn']), i] }
      elsif g < r['ranks']
        r['ranks'].downto(g + 1) { |k| unlearn << [r, k, training_cost(verb, r, k), deep.(r['mn']), i] }
      end
    end
    learn.sort_by! { |_, k, _, dp, i| [dp, i, k] }
    unlearn.sort_by! { |_, k, _, dp, i| [-dp, i, -k] }
    changed = (learn + unlearn).map { |r, *| r['mn'] }.uniq
    warn = rows.filter_map do |r|
      next unless goal.(r['mn']).positive?

      short = training_prereqs(verb, r['mn']).select { |p, rank| by[p] && goal.(p) < rank }
      next if short.empty? || (changed & ([r['mn']] + short.map(&:first))).empty?

      "#{r['name']} needs #{short.map { |p, rank| "#{by[p]['name']} rank #{rank}" }.join(' and ')}."
    end
    { learn: learn.map { |r, k, c, *| [r, k, c] }, unlearn: unlearn.map { |r, k, c, *| [r, k, c] },
      spend: learn.sum { |_, _, c, *| c.to_i }, refund: unlearn.sum { |_, _, c, *| c.to_i },
      unknown: learn.count { |_, _, c, *| c.nil? }, warn: warn }
  end

  def self.training_goals(verb)
    g = @dialog && @dialog[:draft]['goals']
    g.is_a?(Hash) ? (g[verb] ||= {}) : {}
  end

  def self.training_running? = @training_run && @training_run[:state] == :running

  # The footer's Train: the plan, sent to the game a rank at a time.
  def self.training_start
    verb = training_verb
    return if training_running?

    data = training_data[verb]
    return dialog_note('Wait for the list to come from the game.', error: true) unless data && data['state'] == :ready

    plan = training_plan(verb, data['rows'], training_goals(verb))
    steps = plan[:unlearn].map { |r, k, c| ['unlearn', r, k, c] } + plan[:learn].map { |r, k, c| ['learn', r, k, c] }
    return dialog_note('The plan has nothing to train.', error: true) if steps.empty?

    run = @training_run = { verb: verb, state: :running, n: 0, total: steps.size, now: nil, msg: nil, stop: false }
    run[:thread] = Thread.new { training_steps(run, steps, data['points']) }
  end

  def self.training_steps(run, steps, points)
    left = points
    steps.each do |act, row, rank, _cost|
      if run[:stop]
        run[:state] = :stopped
        break
      end
      run[:now] = "#{act == 'learn' ? 'learning' : 'unlearning'} #{row['name']} rank #{rank}"
      ok, why, cost = training_step(run[:verb], act, row, act == 'learn' ? left : nil)
      unless ok
        run[:state] = :failed
        run[:msg] = why
        break
      end
      left -= cost if act == 'learn' && left && cost
      run[:n] += 1
    end
  rescue StandardError => e
    run[:state] = :failed
    run[:msg] = e.message
  ensure
    run[:state] = :done if run[:state] == :running
    run[:now] = nil
    save_settings rescue nil # the costs the game quoted
    training_load(run[:verb], force: true)
    # A tab opened while it ran waited for its list until now.
    other = @dialog && @dialog[:kind] == 'training' ? training_verb : nil
    training_load(other) if other && other != run[:verb]
  end

  # One rank: the command, the game's question (its cost, and the answer it
  # wants), then that answer. Stops when the game refuses, or when the rank
  # costs more than is left. [ok, why not, cost]
  def self.training_step(verb, act, row, left)
    command = "#{verb} #{act} #{row['mn']}"
    reply = training_exchange(command)
    # Some ask for the command twice (feats); never more.
    reply = training_exchange(command) if reply.none? { |l| l.match?(TRAIN_CONFIRM) } && reply.any? { |l| l.downcase.include?("#{command} again") }
    ask = reply.find { |l| l.match?(TRAIN_CONFIRM) }
    return [false, training_why(reply), nil] unless ask

    quote = reply.find { |l| l.match?(TRAIN_QUOTE) }
    m = quote && TRAIN_QUOTE.match(quote)
    cost = m && m[4].to_i
    training_seen(verb, row['mn'], m[2].to_i, cost) if m
    if left && cost && cost > left
      return [false, "#{row['name']} rank #{m[2]} costs #{cost} and #{left} #{left == 1 ? 'point is' : 'points are'} left.", nil]
    end

    done = training_exchange(ask[TRAIN_CONFIRM, 1])
    done.any? { |l| l.match?(TRAIN_DONE) } ? [true, nil, cost] : [false, training_why(done), nil]
  end

  def self.training_why(lines) = lines.find { |l| !l.strip.empty? } || 'The game did not answer.'

  # Sends a command and gives back the game's answer as text lines (to its
  # prompt), which the story still shows. Lines from the room before the
  # answer starts are left out.
  def self.training_exchange(command, timeout: 6)
    q = Queue.new
    hook = "lode_train_#{l6_now}"
    DownstreamHook.add(hook, proc { |line| q << line.to_s; line })
    put command
    got = []
    seen = false
    deadline = l6_now + timeout
    loop do
      wait = deadline - l6_now
      break if wait <= 0

      raw = q.pop(timeout: wait)
      break unless raw
      # What players say is no part of the game's answer.
      next if raw.match?(TRAIN_TALK)

      strip_xml(raw).to_s.split(/\r?\n/).each do |t|
        t = t.strip
        next if t.empty? || t == '>'

        seen ||= t.match?(TRAIN_RELEVANT)
        got << t if seen
      end
      break if seen && raw.include?('<prompt')
    end
    got
  ensure
    DownstreamHook.remove(hook) rescue nil
  end

  # A Training event ([:dialog, :tr, ...]).
  def self.training_event(action, *args)
    d = @dialog
    dr = d[:draft]
    verb = training_verb
    data = training_data[verb] || {}
    rows = data['rows'] || []
    goals = training_goals(verb)
    row = d[:sel].is_a?(Integer) ? rows[d[:sel]] : nil
    set = lambda do |r, value|
      return if r.nil? || training_fixed?(verb, r)

      v = value.to_i.clamp(0, r['max'])
      v == r['ranks'] ? goals.delete(r['mn']) : goals[r['mn']] = v
      d[:ed] += 1
    end
    case action
    when :goal
      r = rows[args[0].to_i]
      set.(r, args[1].to_s.strip.empty? ? r && r['ranks'] : args[1])
    when :add
      r = rows[args[0].to_i]
      if r
        d[:sel] = args[0].to_i # so Max and the goal box are about it
        set.(r, (goals[r['mn']] || r['ranks']).to_i + args[1].to_i)
      end
    when :sort then training_sort(args[0].to_s, args[1])
    when :max then set.(row, row['max']) if row
    when :as_now then set.(row, row['ranks']) if row
    when :clear
      goals.clear
      d[:tkey] += 1
    when :filter
      dr['filter'] = TRAINING_FILTERS.map(&:first).include?(args[0].to_s) ? args[0].to_s : 'all'
      d[:tkey] += 1
    when :refresh then training_load(verb, force: true)
    when :stop then @training_run[:stop] = true if training_running?
    when :pick then dr['pick'] = args[0].to_i
    when :name_plan then dialog_prompt_open('plan_name', :add)
    when :save_plan then training_save_plan(args[0].to_s)
    when :load_plan, :delete_plan
      plans = training_plans
      plan = plans[dr['pick'].to_i]
      return unless plan

      if action == :load_plan
        dr['goals'] = training_clean_goals(plan['goals'])
        d[:tkey] += 1
        dialog_note("Loaded #{plan['name']}.")
      else
        plans.delete_at(dr['pick'].to_i)
        settings['training-plans'] = plans.empty? ? nil : plans
        save_settings
        dr['pick'] = 0
        dialog_note("Deleted #{plan['name']}.")
      end
    end
  end

  # A column's name clicked: the rows in its order (again: the other way
  # round). The Sort by list says which way. The order is taken once, so a
  # row whose goal or cost then changes does not move from under the mouse.
  def self.training_sort(col, way = nil)
    d = @dialog
    return unless %w[name ranks goal cost total type group].include?(col)

    was, dir = d[:tsort]
    dir = way ? (way.to_s == 'desc' ? :desc : :asc) : (was == col && dir == :asc ? :desc : :asc)
    d[:tsort] = nil
    all = Array(training_view(d.merge(draft: d[:draft].merge('filter' => 'all')))[:rows])
    sorted = all.sort_by { |r| [TRAINING_NUMBERS.include?(col) ? r[col.to_sym].to_i : 0, r[col.to_sym].to_s.downcase, r[:name].downcase] }
    sorted.reverse! if dir == :desc
    d[:tsort] = [col, dir, sorted.map { |r| r[:i] }]
  end

  def self.training_plans = Array(settings['training-plans']).select { |p| p.is_a?(Hash) && p['name'].is_a?(String) }

  # Goals as saved: {verb => {mnemonic => ranks}}, numbers only.
  def self.training_clean_goals(g)
    return {} unless g.is_a?(Hash)

    g.each_with_object({}) do |(verb, list), out|
      next unless TRAINING_INFO.key?(verb.to_s) && list.is_a?(Hash)

      kept = list.each_with_object({}) { |(mn, v), h| h[mn.to_s] = v.to_i.clamp(0, 50) if mn.to_s.match?(/\A[a-z][a-z0-9]{0,30}\z/) }
      out[verb.to_s] = kept unless kept.empty?
    end
  end

  def self.training_save_plan(name)
    d = @dialog
    name = name.strip[0, 40]
    return dialog_note('Give the plan a name.', error: true) if name.empty?

    plans = training_plans.reject { |p| p['name'].casecmp?(name) }
    return dialog_note("You can keep #{TRAINING_PLANS_MAX} plans: delete one first.", error: true) if plans.size >= TRAINING_PLANS_MAX

    plans << { 'name' => name, 'goals' => training_clean_goals(d[:draft]['goals']) }
    plans.sort_by! { |p| p['name'].downcase }
    settings['training-plans'] = plans
    save_settings
    d[:draft]['pick'] = plans.index { |p| p['name'] == name }
    d[:prompt] = nil
    d[:tkey] += 1
    dialog_note("Saved the plan #{name}.")
  end

  # Closing the window keeps the goals (they are the plan you come back to).
  def self.training_keep(dr)
    kept = training_clean_goals(dr['goals'])
    settings['training-goals'] = kept.empty? ? nil : kept
    save_settings
  end

  # What the window draws for the tab in view.
  def self.training_view(d)
    verb = training_verb(d[:tab])
    label, points, trains = TRAINING_INFO[verb]
    data = training_data[verb] || {}
    dr = d[:draft]
    run = @training_run
    running = training_running?
    v = { state: data['state'], points_system: points, fixed_system: !trains, filter: dr['filter'] || 'all',
          plans: training_plans.map { |p| p['name'] }, pick: dr['pick'].to_i, busy: data['state'] == :loading || running }
    v[:status] = case data['state']
                 when :loading then "Asking the game for your #{label.downcase}..."
                 when :failed then "The list did not come from the game (#{data['error']}). Refresh asks again."
                 when :ready then training_status(verb, data)
                 else running ? 'The list is read when the training under way ends.' : "Asking the game for your #{label.downcase}..."
                 end
    if run && run[:verb] == verb
      v[:run] = case run[:state]
                when :running then { running: true, text: "Training: #{run[:n]} of #{run[:total]} done, #{run[:now] || 'waiting'}..." }
                when :done then { text: "Done: #{run[:n]} of #{run[:total]} trained.", tone: :positive }
                when :stopped then { text: "Stopped after #{run[:n]} of #{run[:total]}.", tone: :caution }
                else { text: "Stopped after #{run[:n]} of #{run[:total]}: #{run[:msg]}", tone: :danger }
                end
    end
    return v unless data['state'] == :ready || data['rows']

    rows = data['rows'] || []
    goals = (dr['goals'] || {})[verb] || {}
    plan = training_plan(verb, rows, goals)
    v.merge!(training_plan_text(plan, data, points, trains))
    warned = plan[:warn].map { |w| w[/\A(.+?) needs /, 1] }
    v[:planned] = !goals.empty?
    v[:rows] = rows.each_with_index.filter_map do |r, i|
      g = (goals[r['mn']] || r['ranks']).to_i.clamp(0, r['max'])
      next if v[:filter] == 'trained' && r['ranks'].zero?
      next if v[:filter] == 'plan' && g == r['ranks']

      fixed = training_fixed?(verb, r)
      nxt = points && !fixed && g < r['max'] ? training_cost(verb, r, g + 1) : nil
      group = [r['cat'], r['sub']].reject(&:empty?).join(': ')
      { i: i, name: r['name'], ranks: "#{r['ranks']}/#{r['max']}", goal: g.to_s, cost: nxt.to_s, total: points ? training_total(verb, r, g) : '', type: r['type'], group: group,
        full: g >= r['max'], none: g.zero?, sel: d[:sel] == i, fixed: fixed, dir: (g > r['ranks'] ? :up : :down if g != r['ranks']), warn: warned.include?(r['name']) }
    end
    v[:sort] = d[:tsort]&.first(2)
    if d[:tsort]
      place = d[:tsort][2].each_with_index.to_h
      v[:rows] = v[:rows].sort_by { |r| place[r[:i]] || rows.size }
    end
    if d[:sel].is_a?(Integer) && (r = rows[d[:sel]])
      g = (goals[r['mn']] || r['ranks']).to_i.clamp(0, r['max'])
      fixed = training_fixed?(verb, r)
      nxt = points && g < r['max'] ? training_cost(verb, r, g + 1) : nil
      text = "#{r['name']} (#{r['mn']}): rank #{r['ranks']} of #{r['max']}"
      text += ", goal #{g}" if g != r['ranks']
      text += ". The next rank costs #{nxt}." if nxt && !fixed
      text += '.' unless text.end_with?('.')
      needs = training_needs(verb, r['mn'])
      unmet = plan[:warn].find { |w| w.start_with?("#{r['name']} needs ") }
      v[:sel] = { text: text, goal: g, ranks: r['ranks'], max: r['max'], fixed: fixed,
                  needs: unmet || (needs && "Needs: #{needs}."), needs_tone: unmet ? :danger : :neutral }
    end
    v
  end

  def self.training_status(verb, data)
    case verb
    when 'feat' then 'Feats spend no points: how many you may know depends on your level and profession.'
    when 'weapon' then 'Weapon techniques come on their own as your weapon skills grow: there is nothing to train here.'
    else
      name = data['pname'] ? "#{data['pname']} points" : 'Points'
      return "#{name}: not known (the game did not say)." unless data['points']

      text = "#{name}: #{data['points']} to spend"
      text += ", #{data['unlearning']} coming back from unlearning" if data['unlearning'].to_i.positive?
      "#{text}."
    end
  end

  # The plan's line over the list, the Train button's state and its question.
  def self.training_plan_text(plan, data, points, trains)
    return { can_train: false, train_tip: 'Nothing here is trained by hand' } unless trains

    nl = plan[:learn].size
    nu = plan[:unlearn].size
    if (nl + nu).zero?
      return { plan_text: 'No plan yet: +1 and +10 add ranks to a goal, -1 and -10 take them off, or pick a row and type its goal.', can_train: false,
               train_tip: 'Set a goal first' }
    end

    parts = []
    if nl.positive?
      t = "learn #{nl} #{nl == 1 ? 'rank' : 'ranks'}"
      if points
        t += " for #{plan[:spend]} #{plan[:spend] == 1 ? 'point' : 'points'}"
        t += " (#{plan[:unknown]} priced by the game when trained)" if plan[:unknown].positive?
      end
      parts << t
    end
    if nu.positive?
      t = "unlearn #{nu} #{nu == 1 ? 'rank' : 'ranks'}"
      t += " (#{plan[:refund]} #{plan[:refund] == 1 ? 'point comes' : 'points come'} back over time)" if points
      parts << t
    end
    text = "The plan: #{parts.join(', then ')}."
    text += ' Feats unlearn freely only until level 20; after that it takes a FIXSKILL.' if nu.positive? && training_verb == 'feat'
    tone = :positive
    over = points && data['points'] && plan[:spend] > data['points'] ? plan[:spend] - data['points'] : 0
    if over.positive?
      text += " That is #{over} more than you have."
      tone = :danger
    elsif points && data['points'] && nl.positive?
      left = data['points'] - plan[:spend]
      text += " It leaves #{left}."
    end
    unless plan[:warn].empty?
      text += " #{plan[:warn].join(' ')}"
      tone = :caution unless tone == :danger
    end
    label = TRAINING_INFO[training_verb][0]
    { plan_text: text, plan_tone: tone, can_train: over.zero? && !training_running? && data['state'] == :ready,
      train_tip: over.positive? ? 'The plan costs more than you have' : nil,
      confirm: "Train #{label}: #{parts.join(', then ')}? Each rank goes to the game with its own question and answer; " \
               'it stops at the first the game turns down.' }
  end
end
