# Importing Saga's settings.

module Lode
  # --- importing Saga's settings ------------------------------------------------
  SAGA_FILE = 'saga-settings.json'.freeze
  SAGA_HAS = %w[customHighlights customStreams layout macros macroSets fontPrefs displayPrefs scripts ignores triggers].freeze # any of these: Saga's

  # Saga's colours as #rrggbb or #rrggbbaa, else nil.
  def self.saga_color(value)
    value.to_s =~ /\A#(?:\h{6}|\h{8})\z/ ? value.to_s.downcase : nil
  end

  # A Saga pattern as a Ruby one: [source, flags], or nil when it is empty
  # or Ruby cannot read it (JavaScript allows a few things Ruby does not).
  def self.saga_pattern(pattern, regex: false, whole: false, case_sensitive: false)
    pat = pattern.to_s
    return nil if pat.strip.empty?

    src = regex ? pat : Regexp.escape(pat)
    src = "(?<![A-Za-z0-9_])(?:#{src})(?![A-Za-z0-9_])" if whole
    flags = case_sensitive ? '' : 'i'
    saga_regexp(src, flags)
    [src, flags]
  rescue RegexpError
    nil
  end

  # Reads a Saga settings export (Saga: Settings > Export): what the story
  # uses, as LODE keeps it. The custom streams fed from the main window,
  # the highlights (with their groups' defaults and sounds), the triggers,
  # the ignores, the text presets and colour, the switches over the presets
  # and the macro sets. Changes nothing. @return [Hash]
  def self.saga_parse(path = nil)
    path = path.to_s.strip
    path = File.join(defined?(LICH_DIR) ? LICH_DIR : Dir.pwd, SAGA_FILE) if path.empty?
    raise "no Saga settings at #{path}" unless File.file?(path)

    raw = finite_only(JSON.parse(File.read(path, encoding: 'BOM|UTF-8')))
    c = raw['characterSettings'].is_a?(Hash) ? raw['characterSettings'] : raw
    raise "#{path} is not a Saga settings export" unless c.is_a?(Hash) && SAGA_HAS.any? { |k| c[k] }

    skipped = []
    groups = Array(c['highlightGroups']).select { |g| g.is_a?(Hash) }.to_h { |g| [g['id'], g] }
    highlights = Array(c['customHighlights']).filter_map do |h|
      next unless h.is_a?(Hash)

      g = groups[h['groupId']] || {}
      next if h['enabled'] == false || g['enabled'] == false

      pick = ->(k) { h.key?(k) ? h[k] : g[k] }
      pat = saga_pattern(h['pattern'], regex: h['regex'] == true, whole: pick.('wholeWord') ? true : false,
                                       case_sensitive: pick.('caseSensitive') ? true : false)
      unless pat
        skipped << h['pattern'].to_s unless h['pattern'].to_s.strip.empty?
        next
      end
      # A group's Whole Line puts all its rules on the whole line.
      scope = h['scope'] == 'line' || g['wholeLine'] == true ? 'line' : (h['scope'] == 'group' ? 'group' : 'match')
      { 'src' => pat[0], 'flags' => pat[1], 'scope' => scope, 'pattern' => h['pattern'].to_s,
        'color' => saga_color(h['color']) || saga_color(g['color']), 'background' => saga_color(h['background']) || saga_color(g['background']),
        'bold' => pick.('bold') ? true : false, 'italic' => pick.('italic') ? true : false,
        'underline' => pick.('underline') ? true : nil, 'notify' => pick.('notify') ? true : nil,
        'type' => h['highlightType'] == 'flares' ? 'flares' : nil,
        'sound' => h['sound'].is_a?(String) && !h['sound'].strip.empty? ? h['sound'] : nil }.compact
    end
    triggers = Array(c['triggers']).filter_map do |t|
      next unless t.is_a?(Hash) && !t['command'].to_s.strip.empty?

      pat = saga_pattern(t['pattern'], regex: t['regex'] == true, whole: t['wholeWord'] == true,
                                       case_sensitive: t['caseSensitive'] == true)
      unless pat
        skipped << t['pattern'].to_s unless t['pattern'].to_s.strip.empty?
        next
      end
      cooldown = t['cooldownMs'].is_a?(Numeric) ? t['cooldownMs'] / 1000.0 : TRIGGER_COOLDOWN
      line = "/#{pat[0]}/#{pat[1]} => #{t['command'].to_s.strip.gsub(/\r?\n/, '\r')}"
      line += " => #{cooldown.round(3)}" unless (cooldown - TRIGGER_COOLDOWN).abs < 0.001
      t['enabled'] == false ? "# #{line}" : line
    end
    ignores = Array(c['ignores']).filter_map do |h|
      next unless h.is_a?(Hash) && h['enabled'] != false

      pat = saga_pattern(h['pattern'], regex: h['regex'] == true, whole: h['wholeWord'] ? true : false,
                                       case_sensitive: h['caseSensitive'] ? true : false)
      skipped << h['pattern'].to_s if pat.nil? && !h['pattern'].to_s.strip.empty?
      pat && { 'src' => pat[0], 'flags' => pat[1], 'pattern' => h['pattern'].to_s }
    end
    other_sources = []
    streams = (c['customStreams'].is_a?(Hash) ? c['customStreams'].values : Array(c['customStreams'])).filter_map do |st|
      next unless st.is_a?(Hash) && st['id'].to_s =~ /\A\w+\z/

      sources = Array(st['sources'])
      other_sources << st['name'].to_s unless sources.empty? || sources == ['main']
      rules = Array(st['rules']).filter_map do |r|
        next unless r.is_a?(Hash)

        pat = saga_pattern(r['pattern'], regex: r['regex'] == true, case_sensitive: true)
        skipped << r['pattern'].to_s if pat.nil? && !r['pattern'].to_s.strip.empty?
        pat && { 'src' => pat[0], 'flags' => pat[1] }
      end
      { 'id' => "cs_#{st['id']}", 'name' => (st['name'].to_s.strip.empty? ? st['id'].to_s : st['name'].to_s)[0, 40],
        'mode' => st['mode'] == 'copy' ? 'copy' : 'move', 'rules' => rules }
    end
    # Every preset Saga has, whole: a false B, I or U turns off a default one.
    presets = {}
    (c['presetStyles'].is_a?(Hash) ? c['presetStyles'] : {}).each do |key, v|
      next unless STORY_PRESETS.key?(key) && v.is_a?(Hash)

      flag = ->(k) { v.key?(k) ? v[k] == true : nil }
      presets[key] = { 'color' => saga_color(v['color']), 'background' => saga_color(v['background']),
                       'bold' => flag.('bold'), 'italic' => flag.('italic'), 'underline' => flag.('underline') }.compact
    end
    # The switches above the presets, and monsterbold over highlights.
    shown = c['displayPrefs'].is_a?(Hash) ? c['displayPrefs'] : {}
    switches = {}
    { 'roomNameBrackets' => 'room-brackets', 'monoPresetColors' => 'mono-presets',
      'monsterboldOverHighlights' => 'bold-over-highlights' }.each do |from, to|
      switches[to] = shown[from] == true if [true, false].include?(shown[from])
    end
    g = raw['globals'].is_a?(Hash) ? raw['globals'] : {}
    numlock = g['numpadMacrosWithNumLock']
    font = c['fontPrefs'].is_a?(Hash) ? c['fontPrefs'] : {}
    { path: path, character: raw['character'].to_s, highlights: highlights, triggers: triggers, ignores: ignores,
      streams: streams, presets: presets, switches: switches, macros: saga_macros(c),
      numlock: [true, false].include?(numlock) ? numlock : nil, text: saga_color(font['propColor'] || font['color']) || STORY_TEXT,
      skipped: skipped, other_sources: other_sources, raw: raw, own: c }
  end

  # --import-saga (and the setup window's Import now): Saga's file over what
  # is here, as it always was. The highlights, ignores, streams and presets
  # are Saga's; triggers Saga has that are not here are added; the macro sets
  # replace these unless they changed since the last import.
  # @return [Hash] counts, for the message
  def self.saga_import(path = nil)
    p = saga_parse(path)
    raise "#{p[:path]} has no highlights or streams: IMPORT/EXPORT brings in the rest" unless p[:own]['customHighlights'] || p[:own]['customStreams']

    highlights, triggers, ignores, streams, presets = p.values_at(:highlights, :triggers, :ignores, :streams, :presets)
    p[:switches].each { |k, v| settings[k] = v }
    mine = settings['triggers'].to_s.lines.map(&:chomp)
    added = triggers.reject { |l| mine.include?(l) }
    settings['triggers'] = (mine + added).join("\n") unless added.empty?
    # The macro sets replace the Macros tab's, unless it was changed since
    # the last import (then it stays; empty the box to take Saga's).
    macros = p[:macros]
    kept_macros = false
    if macros
      was = settings['macros']
      last = settings['saga'].is_a?(Hash) ? settings['saga']['macros'] : nil
      if was.nil? || was.strip.empty? || was == last
        settings['macros'] = macros[:text]
        settings['macro-set'] = macros[:active] if macros[:active]
      else
        kept_macros = true
      end
    end
    settings['macros-numlock'] = p[:numlock] unless p[:numlock].nil?
    @macro_sets = @macro_bindings = nil
    settings['saga'] = { 'file' => p[:path], 'imported' => Time.now.to_i, 'character' => p[:character],
                         'streams' => streams, 'highlights' => highlights, 'ignores' => ignores, 'presets' => presets,
                         'text' => p[:text], 'macros' => macros && macros[:text] }.compact
    # The imported presets replace the ones changed in the setup window.
    settings.delete('presets')
    save_settings
    @story_rules = @saga_slow = @trigger_rules = nil
    story_repaint if @story_lines
    { highlights: highlights.size, sounds: highlights.count { |h| h['sound'] }, toasts: highlights.count { |h| h['notify'] },
      streams: streams.size, ignores: ignores.size, triggers: added.size, presets: presets.size, skipped: p[:skipped],
      other_sources: p[:other_sources], macros: macros, kept_macros: kept_macros }
  end

  def self.saga_import_message(path = nil)
    r = saga_import(path)
    names = Array(saga['streams']).map { |st| st['name'] } # Saga's, not your own windows
    text = "Imported from Saga: #{r[:highlights]} highlights (#{r[:sounds]} with sounds, #{r[:toasts]} with toasts), " \
           "#{r[:ignores]} ignores, #{r[:presets]} text presets, #{r[:triggers]} new triggers, " \
           "#{r[:streams]} custom streams#{names.empty? ? '' : " (#{names.join(', ')})"}. The streams are parts: CUSTOMIZE LAYOUT places them. IMPORT/EXPORT brings in the layout, fonts and scripts too."
    text += " Skipped #{r[:skipped].size} patterns Ruby cannot read: #{r[:skipped].first(3).map(&:inspect).join(', ')}." unless r[:skipped].empty?
    text += " Only the main window feeds a stream here (#{r[:other_sources].join(', ')} use others too)." unless r[:other_sources].empty?
    if (mac = r[:macros])
      text += if r[:kept_macros]
                ' Macros: yours were changed since the last import, so they stay (empty the Macros box in setup to take Saga\'s).'
              else
                notes = []
                notes << "kept turned off, as they need Saga: #{mac[:skipped]}" if mac[:skipped].positive?
                notes << "left out, Saga's own window keys (the story scrolls and finds by itself): #{mac[:dropped]}" if mac[:dropped].positive?
                " Macros: #{mac[:macros]} in #{mac[:sets]} sets#{mac[:active] ? ", #{mac[:active]} in use" : ''}" \
                  "#{notes.empty? ? '' : " (#{notes.join('; ')})"}."
              end
      text += ' This version of Lich does not pass keys to WebUI windows, so the macro keys wait for Lich to add it.' unless macro_keys?
    end
    msg text
  rescue StandardError => e
    msg "Saga import failed: #{e.message}"
  end
end
