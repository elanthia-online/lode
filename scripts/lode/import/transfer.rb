# Import and export: what goes in a file.

module Lode
  # --- IMPORT/EXPORT (1.40.0) --------------------------------------------------
  # A settings file holds these, in the dialog's order: [key, name, what].
  TRANSFER_CATS = [
    ['window', 'Window', 'Its size, and where it is on the screen'],
    ['layout', 'Layouts', 'Custom 1, your own layouts and the boards you changed'],
    ['streams', 'Custom streams', 'Story windows of your own, and Saga\'s custom streams'],
    ['modules', 'Custom modules', 'Parts you picked, together in one'],
    ['highlights', 'Highlights', 'Text highlights, with their sounds and toasts'],
    ['ignores', 'Ignores', 'Lines the story leaves out'],
    ['triggers', 'Triggers', 'Commands sent when the game says something'],
    ['macros', 'Macros', 'Keys that send commands, every set'],
    ['scripts', 'Scripts', 'Saga\'s scripts, started by .name, and the %variables% they and your macros use'],
    ['text', 'Text presets', 'Colors for speech, monsters, room names... and the story text'],
    ['styles', 'Fonts and colors', 'Each part\'s text style, the text size and the background'],
    ['prefs', 'Preferences', 'SETTINGS, ADVANCED, OPTIONS, the map, and your own hotbar buttons, their keys and quick links']
  ].freeze
  # The lists: with Keep and merge, what the file has comes in and yours stay.
  TRANSFER_LISTS = %w[streams modules highlights ignores triggers macros scripts].freeze
  # Each category's keys (saga.x: settings['saga']['x']). Layout adds the
  # saved arrangements (l6, board-*); Preferences is everything else.
  TRANSFER_KEYS = {
    'window' => %w[window],
    'layout' => %w[design layouts], 'streams' => %w[windows saga.streams], 'modules' => %w[panels],
    'highlights' => %w[saga.highlights], 'ignores' => %w[saga.ignores ignores-off], 'triggers' => %w[triggers triggers-on],
    'macros' => %w[macros macro-set macros-on macros-numlock],
    'scripts' => %w[variables script-sign scripts],
    'text' => %w[presets saga.presets saga.text room-brackets mono-presets bold-over-highlights],
    'styles' => %w[styles font-scale background]
  }.freeze
  # Never among the preferences: the last import's notes, the window (its own
  # category), the migrations, and what scripts may do: no file decides that,
  # nor the one switch for all the characters here.
  TRANSFER_SKIP = %w[saga defaults-rev window text-base training-goals training-seen script-lich export-name map-track].freeze
  TRANSFER_ORDER = %w[window prefs styles text highlights ignores triggers macros streams modules layout scripts].freeze # layout after the parts: its places win
  TRANSFER_FORMAT = 'lode-settings'.freeze
  TRANSFER_FORMATS = [TRANSFER_FORMAT, 'ubersuite-settings'].freeze # read; the first is written
  TRANSFER_BACKUPS = 10 # kept for each character
  TRANSFER_MAX_BYTES = 20 * 1024 * 1024

  def self.lich_folder = defined?(LICH_DIR) ? LICH_DIR : Dir.pwd
  def self.transfer_dir = File.join(lich_folder, 'lode-backups')
  def self.transfer_slot?(key) = key == 'l6' || key.start_with?('board-') || CUSTOM_RX.match?(key)
  def self.transfer_who = (Char.name.to_s rescue '').gsub(/[^A-Za-z0-9]/, '')

  # A file name as typed: in the Lich folder unless it is a whole path.
  def self.transfer_path(name)
    name = name.to_s.strip.delete('"')
    name = File.expand_path(name) if name.start_with?('~')
    name.match?(%r{\A(?:[A-Za-z]:)?[/\\]}) ? name : File.join(lich_folder, name)
  end

  def self.transfer_keys(cat, s = settings)
    case cat
    when 'layout' then TRANSFER_KEYS['layout'] + s.keys.select { |k| transfer_slot?(k) }.sort
    when 'prefs'
      claimed = TRANSFER_KEYS.values.flatten
      s.keys.reject { |k| claimed.include?(k) || TRANSFER_SKIP.include?(k) || transfer_slot?(k) }.sort
    else TRANSFER_KEYS.fetch(cat, [])
    end
  end

  # What is here now, as a file has it: { cat => { key => value } }, copies.
  def self.transfer_collect(cats = TRANSFER_CATS.map(&:first))
    cats.to_h do |cat|
      next [cat, { 'window' => window_now || settings['window'] }] if cat == 'window'
      next [cat, { 'variables' => script_vars.dup, 'script-sign' => script_sign, 'scripts' => saga_scripts.map(&:dup) }] if cat == 'scripts'

      keys = transfer_keys(cat)
      keys |= transfer_button_keys if cat == 'prefs' # none is said too, so a backup puts that back
      [cat, keys.to_h { |k| [k, JSON.parse(JSON.generate([k.start_with?('saga.') ? saga[k[5..]] : settings[k]]))[0]] }]
    end
  end

  # How much of a category there is: [count, more words or nil].
  def self.transfer_count(cat, data)
    data ||= {}
    size = ->(k) { data[k].is_a?(Array) || data[k].is_a?(Hash) ? data[k].size : 0 }
    case cat
    when 'window'
      w = window_clean(data['window'])
      return [0, 'none'] if w == :bad

      [1, "#{w['width']} x #{w['height']}#{w['position'] ? " at #{w['position'].join(', ')}" : ''}"]
    when 'layout'
      slots = data.select { |k, v| transfer_slot?(k) && v.is_a?(Hash) && !v.empty? }.keys
      own = slots.count { |k| CUSTOM_RX.match?(k) }
      boards = slots.count { |k| k.start_with?('board-') }
      words = [slots.include?('l6') ? 'Custom 1' : nil, own.positive? ? "#{own} of your own" : nil,
               boards.positive? ? "#{boards} #{boards == 1 ? 'board' : 'boards'}" : nil].compact
      [slots.size, words.empty? ? 'none' : words.join(', ')]
    when 'streams' then [size.('windows') + size.('saga.streams'), nil]
    when 'modules' then [size.('panels'), nil]
    when 'highlights'
      list = Array(data['saga.highlights'])
      more = %w[sound notify].zip(%w[sounds toasts]).filter_map { |k, w| (c = list.count { |h| h.is_a?(Hash) && h[k] }).positive? ? "#{c} #{c == 1 ? w.chomp('s') : w}" : nil }
      [list.size, more.empty? ? nil : more.join(', ')]
    when 'ignores' then [size.('saga.ignores'), nil]
    when 'triggers' then [data['triggers'].to_s.lines.count { |l| !l.strip.empty? }, nil]
    when 'macros'
      return [0, nil] unless data.key?('macros')

      sets = macro_text_sets(data['macros'].to_s.strip.empty? ? MACRO_DEFAULTS : data['macros'])
      keys = sets.sum { |st| st[:lines].count { |l| (r = macro_parse(l)).is_a?(Hash) && r.key?(:code) } }
      [keys, "#{sets.size} #{sets.size == 1 ? 'set' : 'sets'}"]
    when 'scripts'
      n, vars = size.('scripts'), size.('variables')
      [n + vars, "#{n} #{n == 1 ? 'script' : 'scripts'}, #{vars} #{vars == 1 ? 'variable' : 'variables'}"]
    when 'text'
      n = (Array(data['presets']&.keys) | Array(data['saga.presets']&.keys)).size
      n = 1 if n.zero? && data.values.any? { |v| !v.nil? }
      [n, nil]
    when 'styles'
      n = size.('styles')
      n += 1 if n.zero? && data.values.any? { |v| !v.nil? }
      [n, nil]
    else [data.compact.size, transfer_button_words(data)]
    end
  end

  # What a file holds without the numbers too big to be one (1e999 reads as
  # Infinity, which no page can be drawn with), wherever they are in it.
  def self.finite_only(v)
    bad = ->(x) { x.is_a?(Numeric) && !x.to_f.finite? }
    case v
    when Hash then v.reject { |_, x| bad.(x) }.transform_values { |x| finite_only(x) }
    when Array then v.reject(&bad).map { |x| finite_only(x) }
    else v
    end
  end

  # A highlight, ignore or stream rule Ruby can read.
  def self.transfer_rule?(r)
    r.is_a?(Hash) && r['src'].is_a?(String) && !r['src'].empty? && (saga_regexp(r['src'], r['flags'].to_s) rescue nil) ? true : false
  end

  # A value from a file, checked as this script keeps it; :bad to leave it out.
  def self.transfer_value(key, v)
    rules = ->(list) { Array(list).select { |r| transfer_rule?(r) } }
    case key
    when 'window' then window_clean(v)
    when 'windows'
      Array(v).select { |w| w.is_a?(Hash) && w['id'].to_s.match?(OWN_WINDOW_RX) }.map { |w| w.merge('rules' => rules.(w['rules'])) }
    when 'panels'
      Array(v).select { |p| p.is_a?(Hash) && p['id'].to_s.match?(OWN_PANEL_RX) && p['parts'].is_a?(Array) }
              .map { |p| p.merge('parts' => L6_PANEL_PARTS & p['parts'].map(&:to_s)) }.reject { |p| p['parts'].empty? }
    when 'saga.streams'
      Array(v).select { |st| st.is_a?(Hash) && st['id'].to_s.match?(/\Acs_\w+\z/) }.map { |st| st.merge('rules' => rules.(st['rules'])) }
    when 'saga.highlights', 'saga.ignores' then rules.(v)
    when 'presets', 'saga.presets' then v.is_a?(Hash) ? v.select { |k, st| STORY_PRESETS.key?(k) && st.is_a?(Hash) } : nil
    when 'styles' # each value a word or a number, as Text style keeps them
      return nil unless v.is_a?(Hash)

      v.select { |id, h| id.is_a?(String) && h.is_a?(Hash) }
       .transform_values { |h| h.select { |k, x| k.is_a?(String) && (x.is_a?(String) ? x.size <= 200 : x.is_a?(Numeric) && x.finite?) } }
       .reject { |_, h| h.empty? }
    when 'scripts' then scripts_clean(v)
    when 'variables' then vars_clean(v)
    when 'script-sign' then v.is_a?(String) && v.match?(/\A[^\w\s;*]{1,3}\z/) ? v : :bad
    when 'saga.text' then saga_color(v) || :bad
    when 'battle-dead' then BATTLE_DEADS.key?(v = battle_dead_read(v)) ? v : :bad
    when 'triggers', 'macros' then v.is_a?(String) ? v[0, 200_000] : (v.nil? ? nil : :bad)
    when 'map' then v.is_a?(Hash) ? v : :bad
    when 'design' then board?(v) ? v.to_s : :bad
    when 'layouts'
      Array(v).filter_map { |r| r.is_a?(Hash) && CUSTOM_RX.match?(r['key'].to_s) && r['name'].is_a?(String) ? { 'key' => r['key'], 'name' => r['name'][0, 40] } : nil }
    when *transfer_button_keys then transfer_button_value(key, v)
    else
      return v.is_a?(Hash) ? transfer_places(v) : :bad if transfer_slot?(key)
      return :bad unless key.match?(/\A[a-z0-9-]{1,40}\z/)

      ok = case (d = DEFAULT_SETTINGS[key])
           when true, false then [true, false].include?(v)
           when Numeric then v.is_a?(Numeric)
           when String then v.is_a?(String) && v.size <= 500
           else d.nil? && ([true, false].include?(v) || v.is_a?(Numeric) || (v.is_a?(String) && v.size <= 500))
           end
      ok ? v : :bad
    end
  end

  # A layout's parts and toolbar, each a place, and its groups of tabs.
  def self.transfer_places(v)
    places = v.select { |id, r| id.is_a?(String) && id != 'tabs' && r.is_a?(Array) && r.size == 5 && r[0, 4].all?(Integer) }
    tabs = tabs_clean(v['tabs'])
    tabs.empty? ? places : places.merge('tabs' => tabs)
  end

  # A category from a LODE file, only the keys it may hold, checked.
  def self.transfer_clean(cat, data)
    data = bar_groups_read(data) if cat == 'prefs'
    data.select { |k, _| k.is_a?(String) && (TRANSFER_KEYS.key?(cat) ? TRANSFER_KEYS[cat].include?(k) || (cat == 'layout' && transfer_slot?(k)) : cat == 'prefs' && !TRANSFER_SKIP.include?(k) && !transfer_slot?(k) && !TRANSFER_KEYS.values.flatten.include?(k)) }
        .to_h { |k, v| [k, transfer_value(k, v)] }.reject { |_, v| v == :bad }
  end

  # Saga's file as LODE's categories (what Saga has that means something here).
  # @param layouts [Hash, nil] saga_layouts'
  def self.saga_transfer(p, layouts = nil)
    cats = { 'streams' => { 'saga.streams' => p[:streams] }, 'highlights' => { 'saga.highlights' => p[:highlights] },
             'ignores' => { 'saga.ignores' => p[:ignores] }, 'triggers' => { 'triggers' => p[:triggers].join("\n") },
             'text' => { 'saga.presets' => p[:presets], 'saga.text' => p[:text], 'presets' => nil }.merge(p[:switches]) }
    if (m = p[:macros])
      cats['macros'] = { 'macros' => m[:text], 'macro-set' => m[:active], 'macros-numlock' => p[:numlock] }.compact
    end
    c = p[:own]
    # Only what the file was saved with: a category left out of it changes nothing here.
    { 'streams' => %w[customStreams], 'highlights' => %w[customHighlights], 'ignores' => %w[ignores], 'triggers' => %w[triggers],
      'text' => %w[presetStyles fontPrefs] }.each { |cat, from| cats.delete(cat) if from.none? { |k| c.key?(k) } }
    on = c['displayPrefs'].is_a?(Hash) ? c['displayPrefs']['ignoresEnabled'] : nil
    cats['ignores']['ignores-off'] = !on if cats['ignores'] && [true, false].include?(on)
    cats['layout'] = layouts[:data] if layouts
    styles = saga_styles(c)
    cats['styles'] = styles if styles
    prefs = saga_prefs(p[:raw], c)
    cats['prefs'] = prefs unless prefs.empty?
    scripts = scripts_clean(c['scripts'])
    vars = vars_clean(c['scriptVariables'])
    sign = c['scriptSignifier']
    if scripts.any? || vars.any?
      cats['scripts'] = { 'variables' => vars, 'scripts' => scripts }
      cats['scripts']['script-sign'] = sign if transfer_value('script-sign', sign) != :bad
    end
    cats
  end
end
