# Import and export: the hotbar buttons, their keys and the quick links of your own.

module Lode
  # --- your own buttons and quick links in a settings file ---------------------
  # Kept with the preferences. What they do runs on a click or a key, so each
  # is read as the bars themselves would, and transfer_warnings counts those
  # that can send Lich a command.
  TRANSFER_REGIONS = 500 # buttons one bar's list from a file can name

  TRANSFER_BUTTON_KEYS = [*HOT_OWN.values, 'quick-own', 'hot-keys', *HOT_LISTS.values.flat_map(&:values), 'hot-favorites-order'].freeze
  def self.transfer_button_keys = TRANSFER_BUTTON_KEYS

  # One of them from a file, checked: nil is none, :bad to leave it out.
  def self.transfer_button_value(key, v)
    return nil if v.nil?
    return :bad unless v.is_a?(%w[hot-keys hot-own hot-magic-own].include?(key) ? Hash : Array)

    if (bar = HOT_OWN.key(key))
      own = hot_own(bar, v.first(TRANSFER_REGIONS).to_h { |r, h| [r, h.is_a?(Hash) ? h.select { |_, x| x.is_a?(String) } : nil] })
      over = own.keys.select { |r| hot_new?(r) } - hot_added(own)
      got = own.except(*over).transform_values { |h| h.transform_keys(&:to_s) }
    elsif key == 'quick-own'
      got = quick_own(v.select { |ln| ln.is_a?(Hash) && ln['text'].is_a?(String) && ln['command'].is_a?(String) })
    elsif key == 'hot-keys'
      got = transfer_key_names(hot_keys(v.select { |k, r| k.is_a?(String) && r.is_a?(String) }).to_a.uniq(&:last))
    else
      names = v.grep(String).uniq.first(TRANSFER_REGIONS)
      bar, what = HOT_LISTS.each { |b, lists| (w = lists.key(key)) && (break [b, w]) }
      got = key == 'hot-favorites-order' ? names.select { |r| hot_bar_of(r) } : hot_list(bar, what, names)
    end
    got.empty? ? nil : got
  end

  def self.transfer_key_names(keys) = keys.to_h { |(code, state), region| [macro_key_name(code, state), region] }

  # "3 buttons, 1 quick link", or nil.
  def self.transfer_button_words(data)
    { 'button' => HOT_OWN.values.sum { |k| data[k].is_a?(Hash) ? data[k].size : 0 }, 'quick link' => Array(data['quick-own']).size }
      .filter_map { |name, n| "#{n} #{name}#{'s' if n > 1}" if n.positive? }.join(', ').then { |s| s.empty? ? nil : s }
  end

  # Keep and merge: yours stay. A button you added keeps its place, and the
  # file's by the same number gets a free one, its key and spots following.
  # A usual button both changed is the file's, as are a key and a link's name
  # both have. What the file hides is not hidden here, and what it says of an
  # added button it does not hold is left out: that number may be one of yours.
  def self.transfer_buttons_add(data)
    moved = Hash.new { |_, region| region unless hot_new?(region) }
    lost = 0
    HOT_OWN.each do |bar, key|
      mine = hot_own(bar).transform_values { |h| h.transform_keys(&:to_s) }
      yours = mine.dup
      data[key].to_h.each do |region, h|
        if hot_new?(region)
          same = yours.find { |r, m| hot_new?(r) && m == h }
          if same
            yours.delete(same[0]) # two alike are two
            next moved[region] = same[0]
          end

          if mine.count { |r, m| hot_new?(r) && m['command'] } >= HOT_NEW_MAX[bar]
            lost += 1
            next moved[region] = nil
          end
          moved[region] = mine.key?(region) ? (1..99).lazy.map { |i| "#{HOT_NEW[bar]}#{i}" }.find { |r| !mine.key?(r) } : region
        end
        mine[moved[region]] = h if moved[region]
      end
      settings[key] = mine unless mine.empty?
    end
    HOT_LISTS.each do |bar, lists|
      lists.except(:hidden).each do |what, key|
        list = (hot_list(bar, what) | data[key].to_a.filter_map { |r| moved[r] }).first(TRANSFER_REGIONS)
        settings[key] = list unless list.empty?
      end
    end
    order = (hot_fav_order | data['hot-favorites-order'].to_a.filter_map { |r| moved[r] }).first(TRANSFER_REGIONS)
    settings['hot-favorites-order'] = order unless order.empty?
    links = transfer_merge(quick_own, data['quick-own']) { |ln| ln['text'].downcase }
    lost += [links.size - QUICK_OWN_MAX, 0].max
    settings['quick-own'] = links.first(QUICK_OWN_MAX) unless links.empty?
    got = hot_keys(data['hot-keys']).filter_map { |k, r| moved[r] && [k, moved[r]] }.to_h
    keys = hot_keys.reject { |k, r| got.key?(k) || got.value?(r) }.merge(got)
    settings['hot-keys'] = transfer_key_names(keys) unless keys.empty?
    msg "#{lost} of the file's buttons and quick links did not fit beside yours." if lost.positive?
  end
end
