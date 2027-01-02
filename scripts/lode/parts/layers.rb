# The small layers every part is built from.

module Lode
  class << self
    attr_accessor :model, :art
  end

  def self.commas(n) = n.to_i.to_s.reverse.scan(/\d{1,3}/).join(',').reverse.then { |s| n.to_i.negative? ? "-#{s}" : s }

  # The text size factor for this render (A- / A+), 1 outside a render.
  def self.font_scale = Thread.current[:lode_font] || 1.0

  # A- / A+: the next step down or up from now (a size typed in between goes to the nearest step past it).
  def self.font_step(now, up)
    up ? FONT_STEPS.find { |v| v > now + 0.001 } || FONT_STEPS.last : FONT_STEPS.reverse.find { |v| v < now - 0.001 } || FONT_STEPS.first
  end

  # The WebUI takes text from 6 to 96 pixels; a page with any outside is refused.
  LABEL_PX = [6, 96].freeze

  def self.label(layers, x, y, w, h, text, color, align: :start, size: 11, strong: false, fixed: false)
    # All text follows A- / A+ except the toolbar's own buttons (fixed).
    size = (fixed ? size : (size * font_scale).round(2)).clamp(*LABEL_PX)
    layers << { kind: :label, x: x, y: y, w: w, h: h, text: text.to_s, align: align, font_unit: :px,
                font_size: size, font_family: FONT, foreground: color, emphasis: strong ? :strong : :normal }
  end

  def self.tinted(layers, src, x, y, w, h, color)
    layers << { kind: :image, src: src, x: x, y: y, w: w, h: h, tint: color } if src && w.positive?
  end

  # A rounded bar: tinted end caps around a solid middle (track) or a
  # stretched gradient strip (fill), so the corners stay round at any width.
  def self.rounded(layers, src, x, y, w, h, grad: nil, color: nil)
    r = [Art::RADIUS, h / 2.0].min.ceil
    left = color || rgb(*GRADIENTS[grad][0])
    right = color || rgb(*GRADIENTS[grad][1])
    # A height with no rounded ends drawn for it: square.
    return layers << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: left } if !src[:"cap_l_#{h}"] && w.positive?

    if w < 2 * r
      tinted(layers, src[:"cap_l_#{h}"], x, y, w, h, left)
      return
    end
    tinted(layers, src[:"cap_l_#{h}"], x, y, r, h, left)
    mid = w - 2 * r
    if mid.positive?
      # A pixel under each end, so no seam shows between them.
      layers << { kind: :rectangle, mode: :fill, x: x + r - 1, y: y, w: mid + 2, h: h, color: left }
    end
    tinted(layers, src[:"cap_r_#{h}"], x + w - r, y, r, h, right)
  end

  # A thin outline with rounded corners (square at a height with no ends drawn for it).
  def self.outlined(layers, src, x, y, w, h, color)
    r = [Art::RADIUS, h / 2.0].min.ceil
    if w < 2 * r || !src[:"edge_l_#{h}"]
      return layers << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: y + 0.5, w: [w - 1, 0].max, h: [h - 1, 0].max, color: color, line_width: 1 }
    end
    tinted(layers, src[:"edge_l_#{h}"], x, y, r, h, color)
    [y, y + h - 1].each { |ly| layers << { kind: :rectangle, mode: :fill, x: x + r - 1, y: ly, w: w - 2 * r + 2, h: 1, color: color } } if w > 2 * r
    tinted(layers, src[:"edge_r_#{h}"], x + w - r, y, r, h, color)
  end

  # A button's shape: filled when it is on, else outlined (faintly when it does nothing now).
  def self.button_shape(layers, src, x, y, w, h, lit, dim: false)
    lit ? rounded(layers, src, x, y, w, h, color: GOLD) : outlined(layers, src, x, y, w, h, dim ? EDGE_DIM : EDGE)
  end

  # Text over a bar's edge: dark on the fill, light past it. The edge lies
  # between two letters (bar_edge). tx: where the text starts; cw: a letter's width.
  def self.split_label(layers, tx, y, h, text, edge, size, cw, strong: false)
    n = ((edge - tx) / cw).round.clamp(0, text.length)
    on = text[0, n]
    off = text[n..].to_s
    lead = off.length - off.lstrip.length
    label(layers, tx.round, y, (cw * on.length).ceil + 2, h, on, DARK, size: size, strong: strong) unless on.strip.empty?
    return if off.strip.empty?

    label(layers, (tx + cw * (n + lead)).round, y, (cw * (off.length - lead)).ceil + 2, h, off.lstrip, VALUE, size: size, strong: strong)
  end

  # A fill's edge moved to the nearest gap between letters, so none is cut. spans: [start, letters, letter width].
  def self.bar_edge(edge, spans)
    spans.each { |tx, n, cw| return tx + ((edge - tx) / cw).round * cw if n.positive? && edge > tx && edge < tx + n * cw }
    edge
  end

  # A bar: a thin outline, the filled part, the name on the left and the
  # value on the right, dark where they are on the fill and light past it.
  def self.pill(layers, src, x, y, w, frac, grad, name, value)
    frac = frac.to_f.clamp(0.0, 1.0)
    name = name.to_s
    value = value.to_s
    # Name and value share the bar; when both do not fit they shrink alike.
    need = text_w(name, CAP_SIZE, strong: true) + text_w(value, BODY_SIZE)
    fit = need > w - 16 ? (w - 16) / need : 1.0
    ns = [(CAP_SIZE * fit).round(2), 6 / font_scale].max
    vs = [(BODY_SIZE * fit).round(2), 6 / font_scale].max
    nc = text_w('0', ns)
    vc = text_w('0', vs)
    vx = x + w - 6 - vc * value.length
    fw = w * frac
    fw = bar_edge(x + fw, [[x + 6, name.length, nc], [vx, value.length, vc]]) - x if frac.positive? && frac < 1
    fw = fw.round.clamp(0, w)
    rounded(layers, src, x, y, fw, 13, color: mono? ? BAR_FILL_MONO : BAR_FILL.fetch(grad, BAR_FILL[:mind])) if fw.positive?
    outlined(layers, src, x, y, w, 13, EDGE)
    split_label(layers, x + 6, y, 13, name, x + fw, ns, nc, strong: true)
    split_label(layers, vx, y, 13, value, x + fw, vs, vc)
  end

  VITALS = [[:health, 'HEALTH'], [:mana, 'MANA'], [:stamina, 'STAMINA'], [:spirit, 'SPIRIT']].freeze

  # The doll, its eyes and captions, and the wound badges. @return the body map.
  # nerves_top puts NERVES over the head, in the empty strip a canvas of its own has above it.
  # hurt_only leaves out the eyes, BACK and NERVES that have no wound and no scar.
  def self.figure_layers(l, m, src, nerves_top: false, hurt_only: false)
    hurt = ->(area) { !hurt_only || Array((m[:wounds] || {})[area]).any? { |rank| rank.to_i.positive? } }
    kind = doll_kind(m, src)
    body = kind ? doll_body(kind) : BODY
    body = body.merge('nsys' => ['nerves', body['head'][1] + 19, -6]) if nerves_top
    if kind
      l << doll_layer(doll_src(kind, src), kind)
    elsif src[:figure]
      l << { kind: :image, src: src[:figure], x: 0, y: 4, w: Art::FIG_W, h: Art::FIG_H }
    end
    %w[rightEye leftEye].each do |eye|
      _n, ex, ey = body[eye]
      l << { kind: :image, src: src[:eye], x: ex - 7, y: ey - 4, w: 14, h: 8 } if src[:eye] && hurt.(eye)
    end
    # Fixed: the doll grows with the text already (its column does), so these
    # captions and ranks, drawn on the art, follow the art and not A+ again.
    [%w[back BACK], %w[nsys NERVES]].each do |area, text|
      next unless hurt.(area)

      _n, cx, cy = body[area]
      if area == 'nsys' && nerves_top
        label(l, cx - 39, cy - 5, 40, 9, text, CAPTION, align: :center, size: CHIP_SIZE, strong: true, fixed: true)
      else
        label(l, cx - 13, cy + 6, 26, 9, text, CAPTION, align: :center, size: CHIP_SIZE, strong: true, fixed: true)
      end
    end

    # Badges carry the rank; wounds take the place of scars.
    (m[:wounds] || {}).each do |area, (wound, scar)|
      _name, cx, cy = body[area]
      next unless cx

      rank = wound.to_i.positive? ? wound : scar
      next unless rank.to_i.between?(1, 3)

      kind = area == 'nsys' ? :nerve : (wound.to_i.positive? ? :wound : :scar)
      fill, ring, ink = badge_colors(kind, rank)
      px = BADGE_PX
      tinted(l, src[:dot], cx - px / 2 - 1, cy - px / 2 - 1, px + 2, px + 2, ring)
      tinted(l, src[:dot], cx - px / 2, cy - px / 2, px, px, fill)
      label(l, cx - px / 2, cy - px / 2, px, px, rank.to_s, ink, align: :center, size: 8.5, strong: true, fixed: true)
    end
    # Beside its badge: a wound that bleeds, or one that is bandaged.
    (m[:bleed] || {}).each do |area, row|
      _name, cx, cy = body[area]
      bleed_mark(l, src, cx + (BADGE_PX / 2), cy - (BLEED_MARK_PX / 2) - 1, row) if cx
    end
    body
  end
end
