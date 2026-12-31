# Layouts, panels and story windows of your own.

module Lode
  # --- Layouts of your own (1.40.0) -------------------------------------------

  # Save as new... (d[:sel] :new) or Rename...: the name, and what it copies.
  def self.dialog_apply_layout(fields)
    d = @dialog
    dr = d[:draft]
    name = fields['name'].to_s.strip.gsub(/\s+/, ' ')[0, 40]
    return dialog_note('A layout needs a name.', error: true) if name.empty?

    adding = d[:sel] == :new
    taken = dr['list'].each_with_index.any? { |r, j| r['name'].casecmp?(name) && (adding || j != d[:sel]) } ||
            BOARDS.any? { |_, n, *| n.casecmp?(name) }
    return dialog_note("There is a layout called #{name} already.", error: true) if taken

    if adding
      from = fields['from'].to_s
      from = 'l6' unless from == 'l6' || BOARD_KEYS.include?(from) || layout_list.any? { |k, _| k == from }
      dr['n'] += 1
      key = "new#{dr['n']}"
      dr['list'] << { 'key' => key, 'name' => name, 'from' => from }
      dr['shown'][key] = dr['shown'][from] || layout_shown(from)
      dialog_added(dr['list'].size - 1)
    elsif (r = dr['list'][d[:sel].to_i])
      return dialog_note('Custom 1 keeps its name.', error: true) if r['key'] == 'l6'

      r['name'] = name
      d[:ed] += 1
    end
    d[:prompt] = nil
  end

  # Okay: the new ones copied (from the layouts as they are now), the
  # deleted ones gone, the names kept, and the one to use.
  def self.layouts_save(dr)
    n = layout_top
    made = {}
    rows = dr['list'].reject { |r| r['key'] == 'l6' }.map do |r|
      next { 'key' => r['key'], 'name' => r['name'] } unless r['from']

      key = "custom#{n += 1}"
      settings[key] = layout_copy(r['from'])
      made[r['key']] = key
      { 'key' => key, 'name' => r['name'] }
    end
    keep = rows.map { |r| r['key'] }
    layout_list.each { |k, _| settings.delete(k) unless keep.include?(k) }
    settings['layouts'] = rows.empty? ? nil : rows
    use = made[dr['use']] || dr['use']
    use = 'l6' unless use == 'l6' || BOARD_KEYS.include?(use) || keep.include?(use)
    return if use == settings['design']

    settings['design'] = use
    @l6_arrange = @l6_menu = @l6_options = false
    @l6_drag = @l6_size = @l6_frozen = nil
  end

  # --- Panels of your own ------------------------------------------------------

  # settings['panels']: [{ 'id' => 'cp_u...', 'name', 'parts' => [part ids], 'across' }].
  def self.own_panels
    Array(settings['panels']).select { |p| p.is_a?(Hash) && p['id'].to_s.match?(OWN_PANEL_RX) }
  end

  # Every part's name that is not one of L6's own: Saga's streams, your windows and panels.
  def self.custom_names = (saga_streams + own_panels).to_h { |st| [st['id'], st['name']] }

  def self.dialog_apply_panel(fields)
    d = @dialog
    dr = d[:draft]
    name = fields['name'].to_s.strip.gsub(/\s+/, ' ')[0, 40]
    parts = L6_PANEL_PARTS & Array(fields['parts']).map(&:to_s)
    return dialog_note('A module needs a name.', error: true) if name.empty?
    return dialog_note('Pick the parts it holds.', error: true) if parts.empty?

    p = { 'name' => name, 'parts' => parts, 'across' => fields['across'] == true }
    if d[:sel] == :new
      dr['panels'] << { 'id' => "cp_u#{Time.now.to_i.to_s(36)}#{rand(36**3).to_s(36)}" }.merge(p).merge('hide' => fields['hide'] == true)
      dialog_added(dr['panels'].size - 1)
    elsif (old = dr['panels'][d[:sel].to_i])
      dr['panels'][d[:sel].to_i] = old.merge(p)
      d[:ed] += 1
    end
    d[:prompt] = nil
  end

  # Okay: the panels kept. A new one goes where its parts were (they hidden,
  # when asked) or where there is room, as big as they were together; a
  # deleted one's hidden parts come back.
  def self.panels_save(list)
    before = own_panels
    keep = list.map { |p| p.reject { |k, _| k == 'hide' } }
    settings['panels'] = keep.empty? ? nil : keep
    rects, hidden = l6_layout
    gone = before.reject { |p| keep.any? { |k| k['id'] == p['id'] } }
    gone.flat_map { |p| Array(p['parts']) }.uniq.each { |id| l6_save(id, nil, on: true) if hidden.include?(id) }
    fresh = list.reject { |p| before.any? { |b| b['id'] == p['id'] } }
    return if fresh.empty?

    rects = rects.reject { |id, _| fresh.any? { |p| p['id'] == id } }
    fresh.each do |p|
      boxes = p['parts'].filter_map { |id| rects[id] }
      w, h = if boxes.empty? then [300, 200]
             elsif p['across'] then [boxes.sum { |b| b[2] }, boxes.map { |b| b[3] }.max]
             else [boxes.map { |b| b[2] }.max, boxes.sum { |b| b[3] }]
             end
      w = w.clamp(L6_MIN[0], L6_MAX)
      h = h.clamp(L6_MIN[1], L6_MAX)
      spot = if p['hide'] && (first = boxes.min_by { |b| [b[1], b[0]] })
               p['parts'].each { |id| l6_save(id, nil, on: false) if rects.key?(id) }
               rects = rects.reject { |id, _| p['parts'].include?(id) }
               [first[0], first[1], w, h]
             else
               l6_free_spot(rects, w, h)
             end
      rects[p['id']] = spot
      l6_save(p['id'], spot)
    end
  end

  # A panel's right-click Edit this panel...: CUSTOM PANELS, its box open.
  def self.panel_edit(id)
    dialog_open('panels') unless @dialog && @dialog[:kind] == 'panels'
    d = @dialog
    return unless d && d[:kind] == 'panels'

    i = d[:draft]['panels'].index { |p| p['id'] == id }
    return unless i

    d[:sel] = i
    d[:tkey] += 1
    dialog_prompt_open('panel', :edit)
  end

  # --- Story windows of your own -----------------------------------------------

  # settings['windows']: [{ 'id' => 'cs_u...', 'name', 'phrases' => [...],
  # 'regex', 'case', 'mode' => 'move'|'copy', 'sources' => [stream ids],
  # 'rules' => [{ 'src', 'flags' }] }], the rules made from the phrases.
  def self.own_windows
    Array(settings['windows']).select { |w| w.is_a?(Hash) && w['id'].to_s.match?(OWN_WINDOW_RX) }
  end

  # The dialog's list, your own first: [[:own | :saga, index, row view]].
  def self.window_rows(dr)
    about = lambda do |w|
      words = Array(w['phrases']).first(4).join(', ')
      words = "#{Array(w['rules']).size} patterns" if words.empty? && !Array(w['rules']).empty?
      srcs = WINDOW_SOURCES.select { |id, _| Array(w['sources']).include?(id) }.map(&:last)
      [words, *srcs].reject(&:empty?).join('; ')
    end
    own = dr['windows'].each_with_index.map do |w, i|
      [:own, i, { name: w['name'].to_s, catches: about.(w), copy: w['mode'] == 'copy', saga: false }]
    end
    sg = dr['saga'].each_with_index.map do |w, i|
      [:saga, i, { name: w['name'].to_s, catches: about.(w), copy: w['mode'] == 'copy', saga: true }]
    end
    own + sg
  end

  def self.window_saga?(sel)
    d = @dialog
    sel.is_a?(Integer) && window_rows(d[:draft])[sel]&.first == :saga
  end

  def self.window_saga_note
    dialog_note('That one is a Saga custom stream: change it in Saga, then IMPORT/EXPORT brings it in again.', error: true)
  end

  # Create... or Edit...'s fields, checked and made into the window's rules.
  def self.dialog_apply_window(fields)
    d = @dialog
    dr = d[:draft]
    name = fields['name'].to_s.strip.gsub(/\s+/, ' ')[0, 40]
    phrases = fields['phrases'].to_s.lines.map(&:strip).reject(&:empty?).first(50).map { |p| p[0, 500] }
    regex = fields['regex'] == true
    exact = fields['case'] == true
    sources = WINDOW_SOURCES.map(&:first) & Array(fields['sources']).map(&:to_s)
    return dialog_note('A stream needs a name.', error: true) if name.empty?
    return dialog_note('Give it words to catch, or a game stream to show.', error: true) if phrases.empty? && sources.empty?

    rules = []
    phrases.each do |p|
      pat = saga_pattern(p, regex: regex, case_sensitive: exact)
      return dialog_note("Ruby cannot read #{p.inspect} as a regular expression.", error: true) unless pat

      rules << { 'src' => pat[0], 'flags' => pat[1] }
    end
    w = { 'name' => name, 'phrases' => phrases, 'regex' => regex, 'case' => exact, 'mode' => fields['copy'] == true ? 'copy' : 'move',
          'sources' => sources, 'rules' => rules }
    if d[:sel] == :new
      w = { 'id' => "cs_u#{Time.now.to_i.to_s(36)}#{rand(36**3).to_s(36)}" }.merge(w)
      dr['windows'] << w
      dialog_added(dr['windows'].size - 1)
    elsif (row = window_rows(dr)[d[:sel].to_i]) && row[0] == :own
      dr['windows'][row[1]] = { 'id' => dr['windows'][row[1]]['id'] }.merge(w)
      d[:ed] += 1
    end
    d[:prompt] = nil
  end

  # Okay: the windows kept, each new one shown on this board where there is room.
  def self.windows_save(list)
    before = own_windows.map { |w| w['id'] }
    settings['windows'] = list.empty? ? nil : list
    @story_rules = nil
    fresh = list.map { |w| w['id'] } - before
    return if fresh.empty?

    rects = l6_framed(arrange: true)[0].reject { |id, _| fresh.include?(id) }
    fresh.each do |id|
      spot = l6_free_spot(rects, 360, L6_STREAM_H)
      rects[id] = spot
      l6_save(id, spot)
    end
  end

  # A window's right-click Edit this window...: STORY WINDOWS, its box open.
  def self.window_edit(id)
    dialog_open('windows') unless @dialog && @dialog[:kind] == 'windows'
    d = @dialog
    return unless d && d[:kind] == 'windows'

    i = window_rows(d[:draft]).index { |kind, j, _| kind == :own && d[:draft]['windows'][j]['id'] == id }
    return unless i

    d[:sel] = i
    d[:tkey] += 1
    dialog_prompt_open('window', :edit)
  end

  # A line of a game stream the story does not show (familiar, deaths...):
  # into each window of your own that shows that stream.
  def self.story_from_stream(from, text)
    return if from.nil? || text.to_s.strip.empty?

    rules = story_rules
    to = rules[:streams].select { |st| st[:sources].include?(from) }
    return if to.empty?

    line, = story_paint([[text, nil, nil, false]], text, rules)
    to.each { |st| story_push(st[:id], line) }
  end
end
