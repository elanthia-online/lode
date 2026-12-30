# The bars' look: metal frames with an icon each and faceted fills.

module Lode
  # Each bar is a stack: its fill at full length, a dark cover over the part
  # that is gone, the bright front edge, then the frame (pictures/bars, its
  # icon drawn in), and the live value on top. The icon and the color say which
  # bar it is; its name is in the tooltip. In grayscale the same
  # pieces come from pictures/bars_gray. Text mode keeps the plain bars (pill).
  # Sizes are the bar's own units: L3_BAR_W wide, about a row high.
  BAR_ART_H = 15
  BAR_FILL_X = [13, 95].freeze # where the fill starts and ends
  BAR_TAIL_X = 92 # from here on the cover is a picture, cut to the frame's corners
  BAR_VALUE_X = 91 # where the value ends
  BAR_VALUE_ROOM = 74 # from the icon to there
  BAR_VALUE_MAX = 11.0 # the largest value text, in pixels
  BAR_COVER = [rgb(17, 17, 23), rgb(28, 27, 33)].freeze # its upper and lower part
  BAR_SHADE_PALE = rgb(8, 8, 14, 0.38) # over the near-white Spirit
  BAR_SHADE = rgb(8, 8, 14, 0.25) # over a fill: undimmed, its top is too bright for light text
  CHIP_LIT_TEXT = rgb(255, 228, 155) # on a bonus chip's gold plate
  # The bright front edge of each fill.
  BAR_LIGHT = {
    'health' => rgb(255, 160, 123), 'mana' => rgb(133, 223, 255), 'stamina' => rgb(255, 236, 134),
    'spirit' => rgb(255, 255, 255), 'stance' => rgb(190, 223, 255), 'burden' => rgb(255, 243, 170),
    'mind' => rgb(132, 255, 224), 'weekly' => rgb(213, 190, 255), 'bard' => rgb(255, 244, 146),
    'cleric' => rgb(255, 239, 182), 'empath' => rgb(255, 182, 170), 'paladin' => rgb(243, 249, 255),
    'monk' => rgb(173, 255, 243), 'ranger' => rgb(215, 255, 138), 'rogue' => rgb(255, 177, 172),
    'sorcerer' => rgb(229, 181, 255), 'warrior' => rgb(255, 211, 153), 'wizard' => rgb(162, 250, 255)
  }.freeze
  # A profession resource's frame and fill, by the resource's name.
  BAR_RESOURCES = {
    'luck inspiration' => 'bard', 'lore knowledge' => 'bard', 'devotion' => 'cleric', 'vitality' => 'empath',
    'motes of tranquility' => 'monk', "nature's grace" => 'ranger', 'guile' => 'rogue',
    'necrotic energy' => 'sorcerer', 'grit' => 'warrior', 'essence' => 'wizard'
  }.freeze

  # Whether the bars are drawn as art now.
  def self.bar_art?(src) = !text_mode? && !src[:pics].nil?

  # The frame and the fill a bar has. Stance's icon changes as it opens up;
  # a resource has its profession's (Devotion is clerics' and paladins').
  # @return [Array(String, String)]
  def self.bar_look(kind, name, m)
    case kind
    when :stance
      guard = m[:stance_value].to_i
      [guard >= 80 ? 'stance' : guard >= 40 ? 'stance_mid' : 'stance_open', 'stance']
    when :resource
      return %w[weekly weekly] if name == 'WEEKLY'

      who = BAR_RESOURCES[m[:resource_type].to_s.strip.downcase]
      who = 'paladin' if who == 'cleric' && m[:profession].to_s == 'Paladin'
      [who || 'total', who || 'weekly']
    else [kind.to_s, kind.to_s]
    end
  end

  STANCES = %w[offensive advance forward neutral guarded defensive].freeze

  # The longest texts a bar can come to show, so the size they share stays
  # the same through every stance and as the pools empty and fill.
  def self.bar_longest(kind, value)
    most = value.split('/').last.to_s
    [value, *(kind == :stance ? STANCES : value.include?('/') ? ["#{most}/#{most}"] : [])]
  end

  # The one text size (as a share of BODY_SIZE) every value fits at. The
  # resource bars show no maximum: their tooltip has it.
  def self.bar_value_scale(rows)
    fits = rows.map do |r|
      r[4] = r[4].split('/').first.sub(/\A(\d{3})\.\dk\z/, '\1k') if r[0] == :slim
      BAR_VALUE_ROOM * font_scale / [1, *bar_longest(r[1], r[4].to_s).map { |t| text_w(t, BODY_SIZE, strong: true) }].max
    end
    fits.push(font_scale, BAR_VALUE_MAX / BODY_SIZE).min.floor(3)
  end

  # One bar at x, y.
  def self.bar_art(layers, src, x, y, frac, frame, fill, value)
    dir = "#{src[:pics]}#{mono? ? 'bars_gray' : 'bars'}/"
    frac = frac.to_f.clamp(0.0, 1.0)
    whole = { kind: :image, x: x, y: y, w: L3_BAR_W, h: BAR_ART_H }
    if frac.positive?
      layers << whole.merge(src: "#{dir}fill_#{fill}.png")
      layers << { kind: :rectangle, mode: :fill, x: x + BAR_FILL_X[0], y: y + 2, w: BAR_FILL_X[1] - BAR_FILL_X[0], h: 11,
                  color: fill == 'spirit' ? BAR_SHADE_PALE : BAR_SHADE }
    end
    if frac < 1
      first, last = BAR_FILL_X
      at = (first + (last - first) * frac).round.clamp(frac.positive? ? first + 1 : first, BAR_TAIL_X) # any left shows, any gone too
      [[2, 6], [8, 5]].zip(BAR_COVER) do |(top, h), color|
        layers << { kind: :rectangle, mode: :fill, x: x + at, y: y + top, w: BAR_TAIL_X - at, h: h, color: color }
      end
      layers << whole.merge(src: "#{dir}tail.png")
      if frac.positive?
        layers << { kind: :image, x: x + at - 2, y: y, w: 3, h: BAR_ART_H, src: "#{dir}edge.png", tint: mono? ? MONO_INK : BAR_LIGHT.fetch(fill) }
      end
    end
    layers << whole.merge(src: "#{dir}frame_#{frame}.png")
    bar_value(layers, x, y, value.to_s)
  end

  # The value, light with a dark edge as thick above as below, so it reads on
  # any fill. A label sits on whole units: centered in a box a unit larger, it
  # moves by half.
  def self.bar_value(layers, x, y, text)
    w = text_w(text, BODY_SIZE, strong: true).ceil + 2
    left = x + BAR_VALUE_X + 1 - w
    [[-1, -1], [0, -1], [-1, 1], [0, 1]].each do |dx, dy|
      label(layers, left + dx, y + dy, w + 1, BAR_ART_H, text, DARK, align: :center, size: BODY_SIZE, strong: true)
    end
    label(layers, left, y, w, BAR_ART_H, text, VALUE, align: :center, size: BODY_SIZE, strong: true)
  end
end
