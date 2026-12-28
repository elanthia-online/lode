# The strips of tabs, and their menus.

module Lode
  TAB_ATTACH = 'Attach to another module...'.freeze
  TAB_OUT = 'Unattach (separate again)'.freeze

  # Where each tab is in its strip: [[id, x, width]], as wide as its name, all
  # narrower alike when they do not fit.
  def self.tab_slots(g, names)
    size = tab_size(g)
    want = g[:ids].map { |id| (tab_text_w(l6_name({ names: names }, id).upcase, size) + size * 2.2).ceil }
    room = g[:rect][2]
    k = want.sum > room ? room.to_f / want.sum : 1.0
    x = 0
    g[:ids].zip(want).map do |id, w|
      w = [(w * k).floor, 1].max
      x += w
      [id, x - w, w]
    end
  end

  def self.tab_size(g) = (g[:h] * 0.55).round(1)
  # The strip has the board's text size already (its height does): A+ is not counted twice.
  def self.tab_text_w(text, size) = text_w(text, size, strong: true) / font_scale

  # A group's strip over its part: click a tab to open it, drag it to move it,
  # right-click it for its menu. at: board pixels to a placement.
  def self.tab_strip(b, events, g, names, scale, back, at)
    x, y, w, = g[:rect]
    h = g[:h]
    size = tab_size(g)
    base = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: back },
            { kind: :rectangle, mode: :fill, x: 0, y: h - 1, w: w, h: 1, color: rgb(150, 158, 172, 0.45) }]
    # Always in one order on the page, so a tab keeps the mouse while it moves.
    slots = tab_slots(g, names).sort_by(&:first)
    drag = g[:drag]
    b.instance_exec do
      composite(key: "l6tb_#{g[:host]}", placement: at.(x, y), width: w, height: h, scale: scale, clip_layers: true, layers: base)
      slots.each do |id, tx, tw|
        name = Lode.l6_name({ names: names }, id)
        tx = (g[:from] + drag[:x]).clamp(0, [w - tw, 0].max) if drag && drag[:id] == id
        overlay(key: "l6t_#{id}", placement: at.(x + tx, y), pointer_events: true, pointer_tracking: true, on: Lode.tab_pointer(events, id)) do
          composite(key: "l6tc_#{id}", width: tw, height: h, scale: scale, clip_layers: true, surface_events: true, context_menu: "l6tm_#{id}",
                    layers: Lode.tab_layers(name, tw, h, size, back, on: g[:on] == id, news: g[:news].include?(id), held: drag && drag[:id] == id))
        end
      end
    end
  end

  def self.tab_layers(name, w, h, size, back, on:, news:, held:)
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: back }]
    l << { kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: rgb(150, 158, 172, held ? 0.45 : 0.22) } if on || held
    l << { kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: 2, color: GOLD } if on
    l << { kind: :rectangle, mode: :fill, x: 0, y: h - 1, w: w, h: 1, color: rgb(150, 158, 172, 0.45) } unless on
    l << { kind: :rectangle, mode: :fill, x: w - 1, y: 3, w: 1, h: [h - 6, 1].max, color: rgb(150, 158, 172, 0.45) }
    room = [w - size * 1.6, 1].max
    text = name.upcase
    text = clip_w(text, room * font_scale, size, strong: true) if tab_text_w(text, size) > room
    label(l, 0, 1, w, h - 1, text, on || news ? VALUE : CAPTION, align: :center, size: size, strong: true, fixed: true)
    dot = (size * 0.4).round.clamp(3, 10)
    l << { kind: :rectangle, mode: :fill, x: [w - dot - 3, 0].max, y: 3, w: dot, h: dot, color: GOLD } if news
    tip = "#{name}#{news ? ': new lines' : ''}. #{on ? '' : 'Click to open it, '}#{on ? 'Drag' : 'drag'} to move it, right-click to unattach it"
    l << { kind: :region, key: 'tab', x1: 0, y1: 0, x2: w, y2: h, label: tip }
  end

  # The same handlers every render.
  def self.tab_pointer(events, id)
    @tab_pointers = { queue: events } unless @tab_pointers && @tab_pointers[:queue].equal?(events)
    @tab_pointers[id] ||= {
      pointer_press: proc { |ev| events << [:l6, :press, id, :tab, ev.payload[:x].to_i, ev.payload[:y].to_i, Lode.l6_geometry[0], ev.payload[:button].to_i] },
      pointer_motion: proc { |ev| Lode.l6_motion(events, ev.payload[:x].to_i, ev.payload[:y].to_i) },
      pointer_release: proc { |ev| events << [:l6, :release, ev.payload[:x].to_i, ev.payload[:y].to_i] }
    }.freeze
  end

  # A menu entry's callback, the same one every render.
  def self.tab_proc(events, what, id)
    @tab_procs = { queue: events } unless @tab_procs && @tab_procs[:queue].equal?(events)
    @tab_procs[[what, id]] ||= proc { events << [:dialog, :tab, what, id] }
  end

  # Attach and Unattach in a part's own menu.
  def self.tab_menu_entries(b, events, id, tabbed)
    pick = tab_proc(events, :pick, id)
    out = tab_proc(events, :out, id)
    b.instance_exec do
      button(key: 'tab_to', label: TAB_ATTACH, on: { activate: pick })
      button(key: 'tab_out', label: TAB_OUT, on: { activate: out }) if tabbed
    end
  end

  # Each tab's menu.
  def self.tab_menus(b, events, groups)
    groups.flat_map { |g| g[:ids] }.each do |id|
      hide = part_hide_proc(events, id)
      b.instance_exec do
        group(key: "l6tm_#{id}", menu: :context) do
          Lode.tab_menu_entries(self, events, id, true)
          button(key: 'hide', label: HIDE_PART, on: { activate: hide })
        end
      end
    end
  end

  # The list to attach a part to, open at pos (page pixels).
  def self.tab_attach_menu(b, events, mn, pos)
    rev = mn[:rev]
    b.instance_exec do
      group(key: "tab_attach_#{rev}", menu: :context, open: true, popup_position: pos, on: { dismiss: proc { events << [:dialog, :tab, :closed, rev] } }) do
        button(key: 'head', label: "Attach #{mn[:name]} to:"[0, 80], disabled: true)
        divider(key: 'd')
        mn[:list].each { |id, name| button(key: "to_#{id}", label: name[0, 80], on: { activate: proc { events << [:dialog, :tab, :attach, mn[:id], id] } }) }
      end
    end
  end
end
