# Saga's fonts, colors and choices as LODE's.

module Lode
  # The fonts Saga brings with it: a system seldom has them, so the next one
  # in Saga's own list is used.
  SAGA_FONTS = /\A(?:Merriweather|Inter|Lora|Literata|Source (?:Serif|Sans).*|Crimson.*|EB Garamond|Atkinson.*|JetBrains Mono|IBM Plex.*)\z/i
  SAGA_FONT_KINDS = { 'story' => 'prop', 'speech' => 'prop', 'thoughts' => 'prop', 'announcements' => 'prop', 'hands' => 'loadout' }.freeze

  # One name from a CSS font list, or nil.
  def self.saga_font(family)
    names = family.to_s.split(',').map { |n| n.strip.delete(%q('")) }.reject { |n| n.match?(/\A(?:serif|sans-serif|monospace|system-ui)\z/) }
    name = names.find { |n| STYLE_FONTS.include?(n) } || names.find { |n| !n.match?(SAGA_FONTS) }
    name if name && style_font(name)
  end

  # Saga's size in pixels as a part's size in percent.
  def self.saga_size(px) = px.is_a?(Numeric) && px.positive? ? (px * 100.0 / BODY_SIZE).round.clamp(*STYLE_SIZES) : nil

  # Six digits of a Saga color; LODE's backgrounds are solid.
  def self.saga_solid(value) = saga_color(value)&.slice(0, 7)

  # The styles category: each part's font, size, color and background, and
  # the window's background. What is set here for icons stays.
  # @return [Hash, nil]
  def self.saga_styles(c)
    f = c['fontPrefs']
    return nil unless f.is_a?(Hash)

    streams = (c['customStreams'].is_a?(Hash) ? c['customStreams'].keys : []).grep(/\A\w+\z/).map { |id| "cs_#{id}" }
    mono = saga_font(f['monoFamily'])
    styles = settings['styles'].is_a?(Hash) ? settings['styles'].transform_values(&:dup) : {}
    (L6_IDS + streams).select { |id| style_part?(id) }.each do |id|
      kind = SAGA_FONT_KINDS[id] || (id.start_with?('cs_') ? 'prop' : 'info')
      st = { 'font' => saga_font(f["#{kind}Family"]), 'size' => (saga_size(f["#{kind}Size"]) if style_sizable?(id)),
             'color' => (saga_solid(f["#{kind}Color"]) unless id == 'story') }
      st['fixed'] = mono if kind == 'prop'
      st['font'] = nil if id == 'bars' && face_caps(st['font']) # its words change color where the bar ends, letter by letter
      saga_style_put(styles, id, st, true)
    end
    ctx = saga_context(c['layout'].is_a?(Hash) ? c['layout'] : {}, c, c)
    part_of = ->(tab) { saga_part(tab.to_s, ctx)&.delete_prefix('?') }
    (c['streamFontOverrides'].is_a?(Hash) ? c['streamFontOverrides'] : {}).each do |tab, o|
      id = part_of.(tab)
      std = o.is_a?(Hash) ? o['standard'] : nil
      next unless id && std.is_a?(Hash) && style_part?(id)

      saga_style_put(styles, id, { 'font' => saga_font(std['family']), 'size' => (saga_size(std['size']) if style_sizable?(id)),
                                   'color' => saga_solid(std['color']) })
    end
    backs = c['layout']['panelBgOverrides'] if c['layout'].is_a?(Hash)
    (backs.is_a?(Hash) ? backs : {}).each do |panel, color|
      id = part_of.((ctx[:panels][panel]['activeTabId'] if ctx[:panels][panel].is_a?(Hash)) || panel)
      color = color['color'] if color.is_a?(Hash)
      saga_style_put(styles, id, { 'bg' => saga_solid(color) }) if id && style_part?(id)
    end
    { 'styles' => styles.reject { |_, st| st.empty? }, 'font-scale' => 1.0, 'background' => saga_solid(f['panelBg']) }.compact
  end

  def self.saga_style_put(styles, id, values, clear = false)
    st = (styles[id] || {}).dup
    %w[font fixed size color link bg].each { |k| st.delete(k) } if clear
    st.merge!(values.compact)
    st.delete('size') if st['size'] == 100
    styles[id] = st
  end

  # The preferences category: Saga's switches that LODE has too.
  def self.saga_prefs(raw, c)
    shown = c['displayPrefs'].is_a?(Hash) ? c['displayPrefs'] : {}
    fonts = c['fontPrefs'].is_a?(Hash) ? c['fontPrefs'] : {}
    all = saga_dig(raw, 'globals', 'display')
    all = {} unless all.is_a?(Hash)
    bool = ->(v) { [true, false].include?(v) ? v : nil }
    off = ->(v) { bool.(v).nil? ? nil : !v }
    out = { 'links' => bool.(fonts['linksEnabled']), 'link-colors' => bool.(fonts['keepLinkColors']),
            'link-underline' => bool.(fonts['alwaysUnderlineLinks']), 'item-drag' => bool.(fonts['itemDragEnabled']),
            'toasts' => bool.(c['showToasts']), 'story-prompt' => off.(shown['hideStatusPrompt']),
            'story-split' => (shown['storySplitMode'] != 'disabled' if shown['storySplitMode'].is_a?(String)),
            'story-times' => bool.(saga_dig(shown, 'timestampOverrides', 'story')),
            'display-room' => off.(shown['hideRoomPanelNumbers']),
            'alert-announce' => (!shown['announcementsSound'].empty? if shown['announcementsSound'].is_a?(String)),
            'reconnect' => bool.(all['reconnectAutomatically']), 'reader' => bool.(all['screenReaderMode']) }
    kinds = { spells: 'ActiveSpells', buffs: 'Buffs', cooldowns: 'Cooldowns', debuffs: 'Debuffs', missing: 'MissingSpells' }
    if shown['combineTimers'] == true
      # Buffs, debuffs and cooldowns are one list in Saga too; active spells have a panel of their own there.
      own = c['layout'].is_a?(Hash) && !Array(saga_dig(c, 'layout', 'hiddenTabs')).include?('activespells')
      hide = kinds.select { |k, name| shown["timersShow#{name}"] == false && !(k == :spells && own) }.keys
      out['timers-hide'] = hide.join(',')
    end
    out['part-titles'] = false if saga_bare?(c)
    out.compact
  end

  # Whether every panel that shows has its header off.
  def self.saga_bare?(c)
    l = c['layout']
    return false unless l.is_a?(Hash)

    ctx = saga_context(l, c, c)
    bare = Array(l['hiddenHeaderPanels'])
    ids = Array(l['gridLayout']).filter_map { |g| g['i'].to_s if g.is_a?(Hash) }
    ids = ids.select { |id| (Array((ctx[:panels][id]['tabIds'] if ctx[:panels][id].is_a?(Hash))).map(&:to_s) - ctx[:hidden] - %w[story command]).any? }
    ids.any? && (ids - bare).empty?
  end

  # What the file has that has no place here, in words.
  def self.saga_left_out(c, missing)
    out = missing.any? ? ["Not shown in LODE: #{missing.first(8).join(', ')}."] : []
    have = { 'aliases' => 'aliases', 'substitutes' => 'text substitutions' }.filter_map do |k, name|
      n = Array(c[k]).size
      "#{n} #{name}" if n.positive?
    end
    out << "#{have.join(' and ').capitalize} stay in Saga." if have.any?
    out << 'Your badge picture is not in the file: right-click the doll to pick it as a .png.' if c['badge'].to_s =~ /\w/
    out << 'Saga does not save its window\'s size: maximize LODE\'s, or size it as Saga\'s was.' if c['layout'].is_a?(Hash)
    out
  end
end
