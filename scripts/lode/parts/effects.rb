# Active effects, as icons or text.

module Lode
  # An effects window (buffs, debuffs, or both as EFFECTS: drawn as buffs).
  # rows: rows of icons; area_h: the height under the title, when the
  # window has its own (text only fills it, else rows of icons do).
  def self.effects_layers(l, src, s, y0, rows, list: nil, title: 'EFFECTS', key: 'fx', none: 'No effects', w: SUITE_W, scroll: nil,
                          scroll_id: nil, area_h: nil)
    list ||= s[:effects] || []
    section(l, y0, title, w: w)
    win = fx_window(scroll_id || (key == 'fxd' ? 'debuffs' : 'buffs'))
    in_window(win) do
      if text_mode?
        effects_text(l, y0, area_h || rows * fx_row(win), list, key, none, w, scroll, scroll_id)
      else
        effects_icons(l, src, y0, rows, list, key, none, w, scroll, scroll_id, win)
      end
    end
  end

  # An effect's color, lightened for drawing on the dark background; white in black and white.
  def self.fx_tint(fx) = mono? ? MONO_INK : rgb(*Icons::COLORS.fetch(fx[:color], [150, 158, 172]).map { |c| (c + (255 - c) * 0.45).round })

  # Text only: each effect's name and time on a line, in columns of at
  # least FX_TEXT_COL pixels when the window is wide.
  FX_TEXT_COL = 150
  def self.effects_text(l, y0, area_h, list, key, none, w, scroll, scroll_id)
    cols = [(w - 8) / FX_TEXT_COL, 1].max
    lines = [area_h.to_i / row_px, 1].max
    cw = (w - 8) / cols
    slots = lines * cols
    first = 0
    if scroll
      total = (list.size + cols - 1) / cols
      first = list_clamp(scroll_id, scroll, total - lines)
      shown = list[first * cols, slots] || []
      list_bar(l, w - 3, y0 + title_px, lines * row_px, first, lines, total)
    else
      shown = list.size > slots ? list.first(slots - 1) : list
    end
    shown.each_with_index do |fx, i|
      x = 4 + cw * (i % cols)
      y = y0 + title_px + row_px * (i / cols)
      time = fx[:time].to_s
      tw = time.empty? ? 0 : text_w(fx[:clock] ? '00m' : time, BODY_SIZE).ceil + 4
      name = (fx[:name] || fx[:tip]).to_s
      label(l, x, y, cw - 4 - tw, row_px, clip_w(name, cw - 6 - tw, BODY_SIZE), fx_tint(fx), size: BODY_SIZE)
      unless time.empty?
        label(l, x + cw - 4 - tw, y, tw, row_px, time, VALUE, align: :end, size: BODY_SIZE)
        l.last[:countdown] = { end: fx[:clock][:end_ms], format: 'compact' } if fx[:clock]
      end
      l << { kind: :region, key: "#{key}_#{first * cols + i}", x1: x, y1: y, x2: x + cw - 4, y2: y + row_px - 1, label: fx[:tip] }
    end
    if list.size > slots && !scroll
      label(l, 4 + cw * (cols - 1), y0 + title_px + row_px * (lines - 1), cw - 4, row_px, "+#{list.size - slots + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, y0 + title_px, w - 8, row_px, none, CAPTION, size: BODY_SIZE) if list.empty?
  end

  # Rings of icons with their times under them.
  def self.effects_icons(l, src, y0, rows, list, key, none, w, scroll, scroll_id, win)
    px = fx_px(win)
    ring = fx_ring(win)
    pitch = fx_pitch(win)
    row = fx_row(win)
    per = [(w - 6) / pitch, 1].max
    slots = rows * per
    first = 0
    if scroll
      total = (list.size + per - 1) / per
      first = list_clamp(scroll_id, scroll, total - rows)
      shown = list[first * per, slots] || []
      list_bar(l, w - 3, y0 + title_px - 1, rows * row, first, rows, total)
    else
      shown = list.size > slots ? list.first(slots - 1) : list
    end
    shown.each_with_index do |fx, i|
      x = 4 + pitch * (i % per)
      y = y0 + title_px - 1 + row * (i / per)
      tint = fx_tint(fx)
      clock = fx[:clock]
      if clock && src[:prefix]
        l << { kind: :image, src: src[:prefix] + Icons.ring_name(0), x: x, y: y, w: ring, h: ring, tint: tint }
        l << { kind: :image, src: src[:prefix] + Icons.ring_name(Icons::RING_STEPS), x: x, y: y, w: ring, h: ring, tint: tint,
               sweep: { start: clock[:start_ms], end: clock[:end_ms] } }
      elsif fx[:ring] && src[:prefix]
        l << { kind: :image, src: src[:prefix] + Icons.ring_name(fx[:ring]), x: x, y: y, w: ring, h: ring, tint: tint }
      end
      icon(l, src, fx[:icon], x + 3, y + 3, px, lich: fx[:lich], name: fx[:name])
      tw = [ring + 6, pitch - 2].max
      label(l, [x + (ring - tw) / 2, 0].max, y + ring + 1, tw, row - ring - 1, fx[:time].to_s, VALUE, align: :center, size: CAP_SIZE, strong: true)
      l.last[:countdown] = { end: clock[:end_ms], format: 'compact' } if clock
      l << { kind: :region, key: "#{key}_#{first * per + i}", x1: x, y1: y, x2: x + ring, y2: y + row - 1, label: fx[:tip] }
    end
    if list.size > slots && !scroll
      label(l, 4 + pitch * (per - 1), y0 + title_px - 1 + row * (rows - 1) + (ring - 10) / 2, ring, 10, "+#{list.size - slots + 1}",
            CAPTION, align: :center, size: BODY_SIZE)
    end
    label(l, 4, y0 + title_px, w - 8, row_px, none, CAPTION, size: BODY_SIZE) if list.empty?
  end
end
