# What you know how to do: the hotbars' own headings.

module Lode
  # --- what you know how to do: the hotbar's own headings ------------------------
  # Under the hotbar's usual row: hide, ambush and waylay for those trained in
  # hiding, then every maneuver, weapon technique, shield and armor
  # specialization, feat and warcry Lich says you know. Passive ones have
  # nothing to press and are left out. [heading, Lich's module], by the letter in their keys.
  HOT_MOVES = { 'c' => ['COMBAT MANEUVERS', 'CMan'], 'w' => ['WEAPON TECHNIQUES', 'Weapon'], 's' => ['SHIELD', 'Shield'], 'a' => ['ARMOR', 'Armor'],
                'f' => ['FEATS', 'Feat'], 'y' => ['WARCRIES', 'Warcry'] }.freeze
  HOT_SNEAKS = { 'hot_hide' => 'Hide', 'hot_ambush' => 'Ambush', 'hot_waylay' => 'Waylay' }.freeze
  HOT_MOVE_RX = /\Ahot_p([csafwy])_(\w{2,24})\z/.freeze
  HOT_AIMED = %i[setup attack concentration assault area_of_effect].freeze # these go at your target
  HOT_UNAIMED = %w[berserk].freeze
  HOT_USE_KINDS = { 'debuff' => :attack, 'stun' => :boost, 'spell' => :ward, 'alien' => :help }.freeze

  # The drawn picture of a spell by number or a maneuver by its key, or nil.
  def self.hot_art(id)
    use = Line::USES[id.to_s]
    "#{Line.name_of(id)}.#{use}" if use
  end

  # Draws the pictures a bar is about to show, once each; only what you know is ever drawn.
  def self.hot_ready(ids)
    @hot_drawn ||= {}
    dir = File.join(DATA_DIR, 'lode')
    names = ids.map(&:to_s).select { |id| Line::USES.key?(id) && !@hot_drawn[id] }
    gone = names.reject { |id| File.exist?(File.join(dir, Line.file_name(Line.name_of(id)))) }
    msg "Drawing #{gone.size} hotbar icons (the first time only)..." if gone.size > 20
    names.each { |id| @hot_drawn[id] = true }
    gone.each { |id| Line.ensure(dir, Line.name_of(id).to_s) }
  end

  # Lich's table of one kind, or nil (a Lich without it).
  def self.hot_module(letter)
    name = HOT_MOVES.dig(letter, 1)
    return unless name && defined?(Lich::Gemstone) && Lich::Gemstone.const_defined?(name)

    mod = Lich::Gemstone.const_get(name)
    mod if %i[lookups technique command cost].all? { |m| mod.respond_to?(m) }
  end

  # What you know, by heading: [{ id:, title:, list: [{ key:, id:, short:, long:, name:, ... }] }], looked at now and then.
  def self.hot_moves_known
    now = l6_now
    return @hot_moves if @hot_moves && now - @hot_moves_at < HOT_LOOK

    @hot_moves_at = now
    sneaks = safely('hiding', 0) { Skills.stalking_and_hiding.to_i }.positive? ? HOT_SNEAKS.map { |key, name| { key: key, id: key.delete_prefix('hot_'), name: name } } : []
    groups = [{ id: 'h', title: 'STEALTH', list: sneaks }]
    HOT_MOVES.each { |letter, (title, _)| groups << { id: letter, title: title, list: safely(title, []) { hot_moves_of(letter) } } }
    @hot_moves = groups.reject { |g| g[:list].empty? }
    safely('hotbar icons', nil) { hot_ready(@hot_moves.flat_map { |g| g[:list].map { |mv| mv[:id] } }) }
    @hot_moves
  end

  def self.hot_moves_of(letter)
    mod = hot_module(letter) or return []
    mod.lookups.filter_map do |row|
      short = row[:short_name].to_s
      tech = mod.technique(row[:long_name])
      next if tech[:type] == :passive || !mod[row[:long_name]].positive? || !mod.command(row[:long_name])

      long = row[:long_name].to_s.delete_prefix('covert_art_')
      { key: "hot_p#{letter}_#{short}", id: "#{letter}_#{short}", letter: letter, short: short, long: long,
        name: long.split('_').map { |w| %w[of de the and].include?(w) ? w : w.capitalize }.join(' '), aimed: HOT_AIMED.include?(tech[:type]) && !HOT_UNAIMED.include?(short),
        cost: tech[:cost], again: tech[:cooldown_cost], single: tech[:target_cost], buff: %i[buff martial_stance].include?(tech[:type]) ? tech[:buff] || true : nil }
    end.sort_by { |mv| mv[:name] }
  end

  def self.hot_technique(region) = Array(@hot_moves).flat_map { |g| g[:list] }.find { |mv| mv[:key] == region }

  # The game's names of what is running or cooling, as Lich writes a technique's.
  def self.hot_plain_times(times)
    @hot_plain ||= {}
    @hot_plain.clear if @hot_plain.size > 2000
    plain = ->(list) { list.each_with_object({}) { |(k, ends), out| out[@hot_plain[k] ||= k.to_s.downcase.tr(' -', '__').delete(":'")] = ends } }
    { active: plain.(times[:active]), cooling: plain.(times[:cooling]), named: times[:active], now: times[:now] }
  end

  # One technique as its button: what it costs against what you have, its cooldown, and the time left on what it gave you.
  def self.hot_move_button(mv, plain, target, spent)
    cool = plain[:cooling][mv[:long]] || plain[:cooling][mv[:short]]
    on = mv[:buff] && (plain[:active][mv[:long]] || case mv[:buff]
                                                    when Regexp then plain[:named].find { |k, _| mv[:buff].match?(k.to_s) }&.last
                                                    when String then plain[:named][mv[:buff]]
                                                    end)
    kind, cost = ((cool && mv[:again]) || (target && mv[:single]) || mv[:cost] || {}).first
    have = kind == :mana ? Char.mana.to_i : XMLData.stamina.to_i
    s = hot_spell({ num: mv[:key], cost: cost.to_i }, { active: { mv[:key] => on }.compact, cooling: { mv[:key] => cool }.compact, now: plain[:now] }, cost.to_i.zero? ? 0 : have - 1)
    # Some buffs make a technique free: Lich knows which.
    poor = s[:poor] && !safely('technique cost', false) { hot_module(mv[:letter]).affordable?(mv[:short], target: target ? "##{target}" : '') }
    drawn = hot_art(mv[:id])
    price = cost.to_i.positive? ? "#{cost} #{kind}" : 'free'
    notes = [mv[:name], "#{price}#{' (not enough)' if poor}", ('overexerted' if spent), ('on cooldown' if cool),
             (['active', s[:left] && "#{s[:left]} left"].compact.join(', ') if on), (target ? 'goes at your target' : 'needs a target' if mv[:aimed])]
    { key: mv[:key], top: mv[:name], cap: mv[:short].capitalize, under: price, tip: notes.compact.join(', '), kind: HOT_USE_KINDS[drawn.to_s.split('.').last] || :attack,
      art: :blaze, drawn: drawn || HOT_KIND_DRAWN[:attack], lit: on && !cool ? true : false, dim: poor || spent || (mv[:aimed] && !target) ? true : false,
      cooling: s[:cooling], long: s[:long], time: s[:time], end_ms: s[:end_ms], flash: s[:flash] }
  end

  def self.hot_sneak_button(mv, target, unseen)
    drawn = hot_art(mv[:id])
    hide = mv[:id] == 'hide'
    under, tip = if hide then unseen ? %w[hidden hidden] : ['', 'hide']
                 elsif !unseen then ['hide first', 'you have to be hidden']
                 else target ? ['', 'goes at your target'] : ['no target', 'needs a target']
                 end
    { key: mv[:key], top: mv[:name], cap: mv[:name], under: under, tip: "#{mv[:name]}: #{tip}", kind: HOT_USE_KINDS[drawn.split('.').last], art: :hidden, drawn: drawn,
      lit: hide && unseen, dim: !hide && !(unseen && target) }
  end

  # A technique's button, by its entry in hot_moves_known.
  def self.hot_move_maker(target)
    unseen = checkhidden ? true : false
    spent = Effects::Debuffs.to_h.any? { |k, ends| k.to_s == 'Overexerted' && ends.to_f > Time.now.to_f }
    plain = nil
    ->(mv) { HOT_SNEAKS.key?(mv[:key]) ? hot_sneak_button(mv, target, unseen) : hot_move_button(mv, plain ||= hot_plain_times(hot_times), target, spent) }
  end

  # Every button the hotbar has just now, by key.
  def self.hot_physical = HOT_REGIONS + hot_added(hot_own('hotbar')) + Array(@hot_moves).flat_map { |g| g[:list].map { |mv| mv[:key] } }

  # These of the hotbar's buttons, as drawn under favorites: { key => button }.
  def self.hot_physical_buttons(keys)
    return {} if keys.empty?

    target, corpse = hot_targets
    row = hot_usual_row(hot_row_state(target, corpse)).to_h { |b| [b[:key], b] }
    make = hot_move_maker(target&.id)
    keys.to_h { |k| [k, row[k] || ((mv = hot_technique(k)) && make.(mv))] }.compact
  end

  # The hotbar's headings: [{ id:, title:, folded:, count:, buttons: [...] }], without the
  # favorites while FAVORITES shows them.
  def self.hot_move_groups(target)
    known = hot_moves_known
    favorites = hot_favs_out('hotbar')
    return [] if known.empty?

    order = hot_list('hotbar', :order)
    hidden = hot_list('hotbar', :hidden)
    folded = hot_names_kept('hot-folded')
    by = known.flat_map { |g| g[:list] }.to_h { |mv| [mv[:key], mv] }
    make = hot_move_maker(target)
    put = lambda do |id, title, keys|
      keys = hot_sorted(keys, order) - hidden
      next if keys.empty?

      shut = folded.include?(id)
      buttons = if shut then []
                else keys.map { |k| make.(by[k]) }
                end
      { id: id, title: title, folded: shut, count: keys.size, buttons: buttons }
    end
    known.filter_map { |g| put.(g[:id], g[:title], g[:list].map { |mv| mv[:key] } - favorites) }
  end

  # What a technique's button sends, at the target if it goes at one.
  def self.hot_move_command(region, target)
    at = target ? "##{target}" : ''
    return region == 'hot_hide' ? 'hide' : "#{region.delete_prefix('hot_')} #{at}".strip if HOT_SNEAKS.key?(region)

    letter, short = region.match(HOT_MOVE_RX)&.captures
    mod = hot_module(letter) or return
    mv = hot_technique(region) || hot_moves_of(letter).find { |m| m[:key] == region }
    mv && mod.command(short, mv[:aimed] ? at : '')
  end

  def self.hot_move_send(region)
    target = hot_targets[0]&.id
    return msg 'You have no target: a warcry at nobody is only for show.' if target.nil? && region.start_with?('hot_py_') && hot_technique(region)&.dig(:aimed)

    cmd = hot_move_command(region, target)
    cmd ? do_client(+cmd) : msg("Lich does not know a command for #{hot_usual(region)[0]}.")
  end

  # A heading over some of a bar's buttons: a click folds it or opens it again.
  def self.hot_heading(l, group, key, y, w)
    title = "#{U8[group[:folded] ? 0x25B8 : 0x25BE]} #{group[:title]}#{" (#{group[:count]})" if group[:folded]}"
    label(l, 4, y, w - 8, row_px, title, CAPTION, size: CAP_SIZE, strong: true)
    l << { kind: :region, key: key, x1: 2, y1: y, x2: 2 + text_w(title, CAP_SIZE, strong: true).ceil + 8, y2: y + row_px,
           label: "#{group[:title]}: click to #{group[:folded] ? 'open' : 'fold'}", activates: true }
    y + row_px
  end

  # Buttons side by side from y down, in the bar's fill order. @return [Numeric] where the next thing goes
  def self.hot_spread(l, src, bar, buttons, st, y, w)
    foot = y
    buttons.each_with_index do |b, i|
      x, by, bw = hot_place(bar, i, w, y, st[:look], buttons.size)
      hot_draw(l, src, bar, b, x, by, bw)
      key = (st[:keys] || {})[b[:key]]
      l.last[:label] = clip("Key: #{key}. #{b[:tip]}", 120) if key
      hot_marks(l, bar, b, key, x, by, bw)
      foot = [foot, by + hot_tall(bar) + 4].max
    end
    foot
  end

  # Near the most a canvas takes (everything known and running, as text): the
  # lit fill says it without its outline, then the colored edges go, then the second lines and captions.
  def self.hot_thin(l)
    room = LAYER_LIMIT - 12
    l.reject! { |ly| ly[:kind] == :rectangle && ly[:mode] == :stroke } if l.size > room
    l.reject! { |ly| ly[:kind] == :rectangle && ly[:w] == 3 } if l.size > room
    l.reject! { |ly| ly[:under] } if l.size > room
    l.each { |ly| ly.delete(:under) }
  end
end
