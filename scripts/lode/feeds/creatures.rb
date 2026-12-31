# What is in the room: statuses, health, kills and Onslaught.

# Centralizes the dead-creature lookup (previously inlined at every call
# site) so *cwtest's fake dead creatures show up everywhere real ones
# would -- GameObj.npcs returns nil (not []) when the room's registry is
# empty.
def LodeCreatures.dead_creatures_now
  if LodeCreatures.test_mode
    return (@cw_test_targets || []).select { |t| t.status.to_s.downcase == 'dead' }
  end

  (GameObj.npcs || []).select { |t| t.status.to_s.downcase == 'dead' }
end

# Same idea as dead_creatures_now, but the ALIVE half of *cwtest's fake
# pool -- everywhere GameObj.targets would normally be read.
def LodeCreatures.current_targets_now
  if LodeCreatures.test_mode
    return (@cw_test_targets || []).reject { |t| t.status.to_s.downcase == 'dead' }
  end

  GameObj.targets
end

def LodeCreatures.hazards_enabled?
  LodeCreatures.hazard_display_mode != "off"
end

def LodeCreatures.load_settings!
  LodeCreatures.settings = LodeCreatures.load_window_settings
  LodeCreatures.settings ||= LodeCreatures.deep_merge_hash(LODE_DEFAULT_WINDOW_SETTINGS, {})
  LodeCreatures.window_settings = LodeCreatures.settings["creaturewindow"] ||= {}
  LodeCreatures.display_bounty   = LodeCreatures.window_settings.fetch("display_bounty",   true) # default _on_ so you see an actual bounty line
  LodeCreatures.display_avg_ttk  = LodeCreatures.window_settings.fetch("display_avg_ttk",  false)
  LodeCreatures.display_last_ttk = LodeCreatures.window_settings.fetch("display_last_ttk", false)
  LodeCreatures.display_kpm      = LodeCreatures.window_settings.fetch("display_kpm",      false)
  LodeCreatures.display_claim    = LodeCreatures.window_settings.fetch("display_claim",    true)
  LodeCreatures.target_next_mode = LodeCreatures.window_settings.fetch("target_next_mode", "off")
  LodeCreatures.hazard_display_mode = LodeCreatures.window_settings.fetch("hazard_display_mode", "above")
  LodeCreatures.saga_status_mode = LodeCreatures.window_settings.fetch("saga_status_mode", "unicode")
  LodeCreatures.target_hp_mode = LodeCreatures.window_settings.fetch("target_hp_mode", "off")
  LodeCreatures.target_marker_index = LodeCreatures.window_settings.fetch("target_marker_index", 0)
  LodeCreatures.ucs_mode = LodeCreatures.window_settings.fetch("ucs_mode", false)
  LodeCreatures.grid_cols        = LodeCreatures.window_settings.fetch("grid_cols", 2)
  LodeCreatures.grid_rows        = LodeCreatures.window_settings.fetch("grid_rows", 8)
  LodeCreatures.grid_flow        = LodeCreatures.window_settings.fetch("grid_flow", "row")
  LodeCreatures.dead_inline      = LodeCreatures.window_settings.fetch("dead_inline", false)
  LodeCreatures.header_mode      = LodeCreatures.window_settings.fetch("header_mode", "text")
  LodeCreatures.custom_layout1   = LodeCreatures.window_settings.fetch("custom_layout1", false)
  LodeCreatures.onslaught_timer_enabled = LodeCreatures.window_settings.fetch("onslaught_timer_enabled", false)
  LodeCreatures.onslaught_counter_enabled = LodeCreatures.window_settings.fetch("onslaught_counter_enabled", false)
  LodeCreatures.custom_icons = LodeCreatures.window_settings.fetch("custom_icons", {})
end

def LodeCreatures.ensure_runtime_state!
  @cw_recent_lines ||= []
  @cw_creature_timestamps ||= {}
  @cw_custom_status_cache ||= {}
  @cw_panic_until ||= {}
  @cw_time_to_kill_list ||= []
  @cw_counted_dead_creature_ids ||= {}
  @cw_empyrean_counted_ids ||= {}
  @cw_empyrean_kill_count ||= 0
  @cw_empyrean_since_captain_counted_ids ||= {}
  @cw_empyrean_since_captain_kill_count ||= 0
  @cw_owned_room_kill_count ||= 0
  @cw_owned_room_kill_started_at ||= nil
  @cw_last_kill_activity_at ||= nil
  @cw_last_kill_time ||= nil
  @cw_last_kill_name ||= nil
  @cw_herb_workflow_running ||= false
  @cw_gem_workflow_running ||= false
  @cw_guild_workflow_running ||= false
  @cw_guard_workflow_running ||= false
  @cw_furrier_workflow_running ||= false
  @cw_skin_workflow_running ||= false
  @cw_creature_sequence ||= {}
  @cw_creature_sequence_next ||= 1
  @cw_sequence_room_id ||= nil
end

# Identifies the room for per-room numbering, worked out once per room
# change. Not Room.current on every redraw: in a room Lich's map lacks
# (common on the test instance) each Room.current call rescans the whole
# map, and its nil id never changed between such rooms, so numbering never
# reset. The game's own room UID needs no map; without one, Lich's room id
# (or failing that the room change itself) stands in.
def LodeCreatures.current_room_key
  count = XMLData.room_count
  return @cw_room_key if @cw_room_key_count == count

  @cw_room_key_count = count
  uid = XMLData.room_id.to_i
  @cw_room_key = if uid.between?(1, 4_294_967_296)
                   "u#{uid}"
                 else
                   (id = Room.current&.id) ? "l#{id}" : "c#{count}"
                 end
end

# Assign a persistent arrival-order number to every creature ID we haven't
# seen yet in the current room (living or dead). Numbers are keyed by the
# creature's unique ID, so they survive the creature dying and moving to the
# dead-creature list. Numbering resets when the room changes.
def LodeCreatures.assign_sequence_numbers!(npcs)
  ensure_runtime_state!

  room_id = LodeCreatures.current_room_key
  if @cw_sequence_room_id != room_id
    @cw_sequence_room_id = room_id
    @cw_creature_sequence = {}
    @cw_creature_sequence_next = 1
  end

  npcs.each do |npc|
    next if @cw_creature_sequence.key?(npc.id)
    @cw_creature_sequence[npc.id] = @cw_creature_sequence_next
    @cw_creature_sequence_next += 1
  end
end

def LodeCreatures.sequence_number_for(id)
  ensure_runtime_state!
  @cw_creature_sequence[id]
end

# True for either inline mode ("numbers" or "no_numbers") -- i.e. whenever the
# current target should stay in its sequence slot instead of floating to top.
def LodeCreatures.target_next_inline?
  LodeCreatures.target_next_mode != "off"
end

# True only when arrival-order numbers should actually be displayed.
def LodeCreatures.target_next_numbers?
  LodeCreatures.target_next_mode == "numbers"
end

# Prefix a creature's display label with its arrival-order number, if known
# and if numbers are currently enabled. No-op (returns label unchanged)
# otherwise, so callers don't need to branch.
def LodeCreatures.with_sequence_number(label, id)
  return label unless LodeCreatures.target_next_numbers?
  seq = LodeCreatures.sequence_number_for(id)
  seq ? "#{seq}#{label}" : label
end

# *cwhp "bar" mode column width: sized to fit the longest creature name
# (with sequence-number prefix) currently in `creatures`, so the full-width
# HP bar and the name layered on top of it (creature_cell_xml_bar_layout)
# don't spill past the column edge. See LODE_NAME_CHAR_WIDTH's comment for
# why this is an estimate, not an exact measurement.
def LodeCreatures.dynamic_creature_col_width(creatures)
  longest = creatures.map { |c| LodeCreatures.with_sequence_number(c.noun.to_s, c.id).length }.max || 0
  width = (longest * LodeCreatures::LODE_NAME_CHAR_WIDTH) + LodeCreatures::LODE_NAME_PADDING
  width.clamp(LodeCreatures::CREATURE_COLUMN_WIDTH, LodeCreatures::LODE_DYNAMIC_COL_MAX)
end

def LodeCreatures.push_recent_line(line)
  LodeCreatures.ensure_runtime_state!
  @cw_recent_lines << line
  @cw_recent_lines.shift if @cw_recent_lines.size > 25
end

# Returns true when the line changed a creature's panic state, so the caller
# can queue a redraw.
def LodeCreatures.track_panic_line(line)
  LodeCreatures.ensure_runtime_state!
  if (m = line.match(LodeCreatures::PANIC_START_PATTERN))
    @cw_panic_until[m[1].to_s] = Time.now + LodeCreatures::PANIC_MAX_SECONDS
    true
  elsif (m = line.match(LodeCreatures::PANIC_END_PATTERN))
    !@cw_panic_until.delete(m[1].to_s).nil?
  else
    false
  end
end

def LodeCreatures.panicked?(id)
  LodeCreatures.ensure_runtime_state!
  return false unless id
  expires = @cw_panic_until[id.to_s]
  return false unless expires
  return true if Time.now < expires
  @cw_panic_until.delete(id.to_s)
  false
end

LodeCreatures::CMD_QUEUE = Queue.new unless defined?(LodeCreatures::CMD_QUEUE)

def LodeCreatures.creature_status_fix(status, name = nil, id = nil)
  LodeCreatures.ensure_runtime_state!
  custom_statuses = []

  if name&.match?(/cold wyrm/i)
    @cw_recent_lines.reverse_each do |line|
      case line
      when /cold wyrm plummets toward the ground.*radiating wall of devastation/i
        custom_statuses << "grounded"
      when /cold wyrm's muscles bunch and she launches herself into the air/i
        custom_statuses << "airborne"
      when /Corruscations of color play along a silver-scaled cold wyrm's scaled hide.*disrupting the attack/i
        custom_statuses << "shielded"
      else
        next
      end
      break
    end

    # Cache logic
    if !custom_statuses.empty? && id
      @cw_custom_status_cache[id] = custom_statuses
    elsif id && @cw_custom_status_cache.key?(id)
      custom_statuses = @cw_custom_status_cache[id]
    end
  end

  # Text-parsed fallback (GameObj's "that appears X" room text). Still needed
  # for "held" and "frozen"/"terrified", which crtrStatus and the combat
  # message parser don't currently track under any canonical name -- but this
  # can only ever surface ONE word, since the room text itself only ever
  # names one status even when several are simultaneously active.
  text_status = case status
                when /calmed|calm/i then "calmed"
                when /frozen|immobilized|terrified/i then "frozen"
                when /held/i then "held"
                when /rooted/i then "rooted"
                when /unconscious|slumber|sleeping/i then "unconscious"
                when /webbed|webbing/i then "webbed"
                when /stunned/i then "stunned"
                when /prone|lying down|knocked to the ground/i then "prone"
                when /flying/i then "flying"
                when /sitting/i then "sitting"
                when /sounds/i then "sounds"
                when /kneeling/i then "kneeling"
                else nil
                end

  # crtrStatus-driven statuses (Creature[id].statuses) can hold several
  # simultaneously-true flags at once (e.g. stunned AND prone), unlike the
  # room text above which only ever mentions one. This is the primary,
  # multi-value source; text_status only adds words it can't otherwise cover.
  crtr_statuses = LodeCreatures.crtr_status_list(id)

  all_statuses = crtr_statuses.dup
  all_statuses << text_status if text_status
  all_statuses << "panic" if LodeCreatures.panicked?(id)
  all_statuses.concat(custom_statuses)
  all_statuses = all_statuses.compact.uniq
  all_statuses.empty? ? nil : all_statuses.join(" ")
end

# Live crtrStatus-driven status list for a creature (see
# CRTR_STATUS_DISPLAY_MAP), translated to creature_status_fix's icon-table
# vocabulary. Returns [] when there's no id or no matching Creature record.
def LodeCreatures.crtr_status_list(id)
  return [] unless id

  creature = Creature[id] rescue nil
  return [] unless creature

  (creature.statuses || []).map { |s| LodeCreatures::CRTR_STATUS_DISPLAY_MAP[s] || s }
end

# Values are XML numeric character references (not raw UTF-8 literals).
# Raw non-ASCII bytes embedded directly in a dialog control's value=''
# attribute don't survive Saga's dialog-control rendering intact; numeric
# character references are plain ASCII text that any XML-ish parser decodes
# reliably, same idea as how sanitize_xml already escapes & < > ' " for
# these same attributes.
LODE_SAGA_STATUS_ICONS_UNICODE = {
  /\bcalmed\b/i        => "&#x262E;",   # U+262E peace symbol
  /\bfrozen\b/i        => "&#x2744;",   # U+2744 snowflake
  /\bheld\b/i          => "&#x2327;",   # U+2327 x in a rectangle box
  /\brooted\b/i        => "&#x2693;",   # U+2693 anchor
  /\bunconscious\b/i   => "&#x1DBB;&#x1DBB;&#x1DBB;", # U+1DBB x3 modifier letter small z
  /\bwebbed\b/i        => "&#x203B;",   # U+203B reference mark
  /\bstunned\b/i       => "&#x2739;",   # U+2739 six pointed black star
  /\bprone\b/i         => "&#x21D3;",   # U+21D3 downwards double arrow
  /\bflying\b/i        => "&#x21D1;",   # U+21D1 upwards double arrow
  /\bnatures_decay\b/i => "&#x273F;", # U+273F black florette
  /\bpanic(?:ked)?\b/i => "&#x203C;", # U+203C double exclamation mark
  /\broundtime\b/i     => "&#x231B;" # U+231B hourglass with flowing sand
}.freeze

LODE_SAGA_STATUS_ICONS_EMOJI = {
  /\bcalmed\b/i                         => "&#x1F60C;",           # U+1F60C relieved face
  /\bfrozen\b/i                         => "&#x2744;&#xFE0F;",    # U+2744 snowflake
  /\bheld\b/i                           => "&#x26D3;&#xFE0F;",    # U+26D3 chains
  /\brooted\b/i                         => "&#x1FAB5;",           # U+1FAB5 wood log
  /\b(?:unconscious|sleeping|sleep)\b/i => "&#x1F4A4;", # U+1F4A4 zzz
  /\bwebbed\b/i                         => "&#x1F578;&#xFE0F;",   # U+1F578 spider web
  /\bstunned\b/i                        => "&#x26A1;",            # U+26A1 high voltage
  /\bprone\b/i                          => "&#x2B07;&#xFE0F;",    # U+2B07 down arrow
  /\bflying\b/i                         => "&#x1FABD;",           # U+1FABD wing
  /\bsitting\b/i                        => "&#x1FA91;",           # U+1FA91 chair
  /\bkneeling\b/i                       => "&#x1F9CE;",           # U+1F9CE person kneeling (from playerwindow)
  /\bsounds\b/i                         => "&#x1F442;",           # U+1F442 ear (matches effectsbar)
  /\bnatures_decay\b/i                  => "&#x1F940;", # U+1F940 wilted flower
  # -- combat-module statuses (creature.add_status), matches effectsbar's DEBUFF_ICON_MAP --
  /\bweakened\b/i                       => "&#x1FAE0;",           # U+1FAE0 melting face (matches effectsbar)
  /\bsilenced\b/i                       => "&#x1F507;",           # U+1F507 muted speaker (matches effectsbar)
  /\bblind(?:ed)?\b/i                   => "&#x1F60E;", # U+1F60E smiling face with sunglasses (matches effectsbar)
  /\bburning\b/i                        => "&#x1F525;",           # U+1F525 fire (matches effectsbar)
  /\bdisarmed\b/i                       => "&#x1FAF3;",           # U+1FAF3 palm down hand (matches effectsbar)
  /\bslow(?:ed)?\b/i                    => "&#x1F40C;",           # U+1F40C snail (matches effectsbar)
  /\bterrified\b/i                      => "&#x1F631;",           # U+1F631 face screaming in fear (matches effectsbar)
  /\bpoisoned\b/i                       => "&#x1F922;",           # U+1F922 nauseated face (matches effectsbar)
  /\bparalyzed\b/i                      => "&#x1F5FF;",           # U+1F5FF moai (matches effectsbar)
  /\bvulnerable\b/i                     => "&#x1F4A5;",           # U+1F4A5 collision (matches effectsbar)
  /\bdisoriented\b/i                    => "&#x1F635;&#x200D;&#x1F4AB;", # U+1F635 200D 1F4AB face with spiral eyes
  /\blimb_favored\b/i                   => "&#x1FA79;", # U+1FA79 adhesive bandage
  /\bpanic(?:ked)?\b/i                  => "&#x203C;&#xFE0F;", # U+203C double exclamation mark
  /\bdazed\b/i                          => "&#x1F300;",           # U+1F300 cyclone -- distinct from disoriented's spiral-eyes icon above; both are real, separate statuses (see STATUS_DURATIONS in lib/common/creature/creature_base.rb)
  /\broundtime\b/i                      => "&#x231B;"             # U+231B hourglass with flowing sand
}.freeze

LODE_SAGA_DEAD_ICON_EMOJI = "&#x1F480;" # U+1F480 skull

def LodeCreatures.saga_status_icon_table
  case LodeCreatures.saga_status_mode
  when "emoji"
    LODE_SAGA_STATUS_ICONS_EMOJI
  when "unicode"
    LODE_SAGA_STATUS_ICONS_UNICODE
  else
    nil
  end
end

# Saga renders these numeric XML entities when the header is in emoji mode.
LODE_HEADER_ICONS_SAGA = {
  hazards: "&#x26A0;&#xFE0F; ",
  dead: "&#x1F480; ",
  creatures: "&#x1F400; "
}.freeze

# Native/Saga dialog header icon -- "" unless this is actually a Saga
# client (the numeric-entity technique only works there; Wrayth/Stormfront
# would show the literal "&#x..." text). Only ever called from the *cwheaders
# "emoji" mode path, so no separate mode gate is needed here.
def LodeCreatures.header_icon(kind)
  return "" unless $frontend == 'saga'

  LodeCreatures::LODE_HEADER_ICONS_SAGA[kind] || ""
end

# Icon + bare count, no label text or colon -- the combined-header-row
# format from *cwheaders' 3+-column layout, reused as-is by *cwcustom1.
def LodeCreatures.combined_header_value(count, icon_kind)
  "#{LodeCreatures.header_icon(icon_kind)}#{count}"
end

# Saga-panel-only status text -> XML-numeric-entity substitution, gated by
# LodeCreatures.saga_status_mode ("text"/"unicode"/"emoji", cycled via
# *cwstatus). Apply this after sanitize_xml so the entities stay intact.
def LodeCreatures.saga_status_display(sanitized_text)
  return sanitized_text if sanitized_text.nil? || $frontend != 'saga'

  table = LodeCreatures.saga_status_icon_table
  return sanitized_text unless table

  display = sanitized_text.dup
  table.each { |pattern, icon| display.gsub!(pattern, icon) }
  # Word-separating spaces survive substitution as gaps in front of and
  # between the now-adjacent icons (name-to-first-icon, and icon-to-icon for
  # multiple simultaneous statuses); collapse any whitespace that sits
  # directly in front of an entity reference so icons sit flush against the
  # name and each other. Only matches whitespace immediately before "&#x", so
  # a plain-text status word with no icon (e.g. custom_statuses) keeps its
  # separating space either side, since nothing after it is an entity.
  display.gsub!(/\s+&#x/, '&#x')
  display
end

# Prefixes a dead-creature label with the dead icon when in emoji mode.
# There's no dedicated unicode glyph for "dead" in the special-character
# set, so text/unicode modes leave the label as-is (the "Dead Creatures:"
# section header already conveys it).
def LodeCreatures.saga_dead_label(sanitized_text)
  return sanitized_text if sanitized_text.nil? || $frontend != 'saga'
  return sanitized_text unless LodeCreatures.saga_status_mode == "emoji"

  "#{LODE_SAGA_DEAD_ICON_EMOJI}#{sanitized_text}"
end

# Enables the shared Combat::Tracker damage/UCS feed (lib/gemstone/combat)
# when *cwhp or *cwucs needs it, so current_hp/hp_percent reflect actual
# damage (instead of always reading full health) and Creature[id]'s
# ucs_position/ucs_tierup actually get populated. Combat::Tracker is a
# single per-character toggle shared with other scripts (e.g.
# eo_creaturebar.lic), so this only turns it ON when needed -- it's never
# turned back off from here, since other scripts/windows may also depend
# on it staying enabled.
def LodeCreatures.ensure_hp_tracking!
  return unless defined?(Combat::Tracker)

  # Subscribed unconditionally (even if tracking was already enabled by
  # something else) -- Tracker.on(..., name:) is idempotent like
  # DownstreamHook.add, so repeat calls just replace the same handler
  # rather than stacking. Without this, the HP bar/text only redraws on
  # targets_snapshot changing (id:status:name -- no HP in it) or the main
  # loop's 1-second heartbeat (creaturewindow.lic:4282), so a hit that
  # doesn't flip a status could sit stale for up to a second. creature_hp.lic
  # (the crtrStatus bridge for the native Saga combat panel) already pushes
  # a fresh value within 250ms of every :damage event -- this closes that
  # same gap for the in-window bar/text instead of waiting on the heartbeat.
  Combat::Tracker.on(:damage, name: 'creaturewindow_hp') do |_type, _data|
    LodeCreatures.request_redraw if LodeCreatures.target_hp_mode != "off"
  end

  return if Combat::Tracker.enabled?

  Combat::Tracker.enable!
  respond "LODE: enabled Combat::Tracker damage/UCS tracking (needed for creature HP and UCS)."
rescue StandardError => e
  respond "Creaturewindow: could not enable Combat::Tracker (#{e.message})."
end

# `gameobj` is a GameObj entry (from GameObj.targets), which has no HP data
# of its own, so this looks up the matching Creature[] record.
def LodeCreatures.target_hp_creature(gameobj)
  return nil unless gameobj

  Creature[gameobj.id] rescue nil
end

# Live "###/### hp" readout (current/max) for the current target, driven by
# Combat::Tracker's damage tracking (see ensure_hp_tracking!). Returns nil
# when there's no Creature record or its max_hp isn't known.
def LodeCreatures.target_hp_line(gameobj)
  creature = LodeCreatures.target_hp_creature(gameobj)
  max_hp = creature&.max_hp
  return nil unless max_hp && max_hp > 0

  "#{creature.current_hp}/#{max_hp} hp"
end

# *cwhp "bar" mode, extended to every creature in the grid via a REAL
# native Saga <progressBar> reskinned green/red by <skin name='healthBar'>,
# the exact same client-rendered bar creature_hp.lic unlocks for Saga's own
# built-in FOES combat panel (by enriching the game's own <crtrStatus
# health=/maxhealth=> attributes) -- see uberbar_eo.lic's vitals bars for
# the same <skin controls='...'>/<progressBar> pairing. This replaces the
# old hand-drawn 10-segment emoji-block bar entirely; there is no longer a
# text fallback baked into the name label itself.
#
# Reads the same Creature[]-driven HP data (current_hp/max_hp/hp_percent)
# as target_hp_line. Returns '' when off, dead, or HP unknown, so callers
# can blindly concatenate the result.
#
# text='' customText='t' (per the user, the bar should be bare fill/color
# with the creature's name centered over it, no health text at all) --
# omitting customText entirely was tried first and confirmed (live,
# in-game) to fall back to Saga's own default value% text instead of
# blank, so it must be forced to an explicit empty string instead of left
# unset.
LODE_HP_BAR_SKIN = 'healthBar'

def LodeCreatures.creature_hp_bar_xml(id, creature, left, top, width, height)
  return '' unless LodeCreatures.target_hp_mode == "bar"

  hp_creature = LodeCreatures.target_hp_creature(creature)
  max_hp = hp_creature&.max_hp
  return '' unless max_hp && max_hp > 0

  bar_id = "cwhp_#{id}"
  "<skin id='cwhps_#{id}' name='#{LodeCreatures::LODE_HP_BAR_SKIN}' controls='#{bar_id}' " \
  "left='#{left}' top='#{top}' width='#{width}' height='#{height}'/>" \
  "<progressBar id='#{bar_id}' value='#{hp_creature.hp_percent.to_i}' text='' customText='t' " \
  "left='#{left}' top='#{top}' width='#{width}' height='#{height}'/>"
end

# Appends a single UCS row for the current target (*cwucs): "Pos: N" and
# "Tup: <action>" (headers dropped to bare "N     <action>" when
# header_mode is "off", matching how the Creatures:/Hazards:/Dead
# Creatures: headers already behave elsewhere in this file). Both values
# render as <link>s rather than <label>s -- per Saga 0.9.8, <label> text
# never tracks any font override/preset at all, only <link> does -- with
# the position link left inert (blank cmd) since it's display-only, while
# the Tup link, when a tierup is actually open, doubles as the action
# button for it (clicking it throws that attack at the current target).
# No-op (output/top unchanged) when the mode is off or nothing's tracked
# yet for this target.
def LodeCreatures.append_target_ucs_row(output, target_creature, left, top, width, row_height)
  return [output, top] unless LodeCreatures.ucs_mode && target_creature

  ucs = LodeCreatures.ucs_data_for(target_creature)
  return [output, top] unless ucs

  show_headers = LodeCreatures.header_mode != "off"
  pos_text = ucs[:position] ? ucs[:position].to_s : "-"
  tierup_text = ucs[:tierup] ? ucs[:tierup].capitalize : "-"

  pos_value = show_headers ? "Pos: #{pos_text}" : pos_text
  tup_value = show_headers ? "Tup: #{tierup_text}" : tierup_text

  pos_width = (width * 0.35).round
  tup_width = width - pos_width
  tup_left = left + pos_width

  output += "<link id='ucs_position' value='#{pos_value}' cmd='' echo='' justify='left' left='#{left}' top='#{top}' width='#{pos_width}' height='#{row_height}' />"

  tierup_cmd = ucs[:tierup] ? "#{ucs[:tierup]} ##{target_creature.id}" : ''
  tierup_echo = ucs[:tierup] ? "#{tierup_text} attempt" : ''
  output += "<link id='ucs_tierup' value='#{tup_value}' cmd='#{tierup_cmd}' echo='#{tierup_echo}' justify='left' left='#{tup_left}' top='#{top}' width='#{tup_width}' height='#{row_height}' />"

  top += row_height
  [output, top]
end

# Builds "name (status)" normally, but drops the parentheses when the Saga
# panel is about to render status as a unicode/emoji symbol instead of a
# word -- "Rat" plus the symbol reads better than "Rat (symbol)". The space
# kept here (rather than joining flush) is required for saga_status_display's
# \b word-boundary icon matching to find the first status word -- "Ratstunned"
# has no boundary between the two words, so the icon substitution would
# silently fail and leave the literal word behind. saga_status_display strips
# this space back out once it's confirmed an icon actually replaced the word.
def LodeCreatures.saga_wrap_status(name, status)
  return name.to_s if status.nil?
  return "#{name} #{status}" if $frontend == 'saga' && LodeCreatures.saga_status_mode != 'text'

  "#{name} (#{status})"
end

# Builds the final <link> value='' contents for a creature label: applies
# saga status-icon substitution, then (when is_target) marks it as the
# current target -- "**label**" bolding in text/unicode mode, or a single
# left-side icon (*cwtargetid) in Saga emoji mode instead of wrapping both
# sides. The icon has to be added AFTER sanitize_xml/status-icon
# substitution, since it's an XML numeric entity that sanitize_xml would
# otherwise escape (same reason saga_status_display runs post-sanitize).
def LodeCreatures.finalize_creature_label(label_value, is_target)
  emoji_target = is_target && $frontend == 'saga' && LodeCreatures.saga_status_mode == 'emoji'
  label_value = "**#{label_value}**" if is_target && !emoji_target

  display = LodeCreatures.saga_status_display(LodeCreatures.sanitize_xml(label_value))

  if emoji_target
    icon = LodeCreatures::TARGET_MARKER_ICONS[LodeCreatures.target_marker_index] || LodeCreatures::TARGET_MARKER_ICONS.first
    display = "#{icon}#{display}"
  end

  display
end

def LodeCreatures.riding?(creature_id)
  creature = Creature[creature_id] rescue nil
  creature&.crtr_flag?(:rider) == true
end

def LodeCreatures.riding_marker_xml(id_prefix, creature_id, left, top, row_height, cmd, is_target = false)
  return "" unless $frontend == 'saga' && LodeCreatures.saga_status_mode == 'emoji'
  return "" if is_target
  return "" unless LodeCreatures.riding?(creature_id)

  marker_height = [row_height / 2 + 2, 1].max
  mammoth = "&#x1F9A3;"
  first_id = "#{id_prefix}_rider_top"
  second_id = "#{id_prefix}_rider_bottom"
  marker = "<link id='#{first_id}' value='#{mammoth}' cmd='#{cmd}' echo='Riding' justify='left' left='#{left}' top='#{top}' width='20' height='#{marker_height}' />"
  marker << "<link id='#{second_id}' value='#{mammoth}' cmd='#{cmd}' echo='Riding' justify='left' left='#{left}' top='#{top + marker_height}' width='20' height='#{marker_height}' />"
  marker
end

def LodeCreatures.calculate_avg_ttk
  LodeCreatures.ensure_runtime_state!
  return "N/A" if @cw_time_to_kill_list.empty?
  avg_ttk = @cw_time_to_kill_list.sum / @cw_time_to_kill_list.size
  format("%.2f sec", avg_ttk)
end

def LodeCreatures.register_kill_activity
  LodeCreatures.ensure_runtime_state!
  @cw_last_kill_activity_at = Time.now
end

def LodeCreatures.reset_kill_metrics_if_inactive(dead_creatures, inactivity_seconds: 300)
  LodeCreatures.ensure_runtime_state!
  return if @cw_last_kill_activity_at.nil?
  return if (Time.now - @cw_last_kill_activity_at) < inactivity_seconds

  @cw_time_to_kill_list.clear
  @cw_last_kill_time = nil
  @cw_last_kill_name = nil
  @cw_owned_room_kill_count = 0
  @cw_owned_room_kill_started_at = nil
  @cw_counted_dead_creature_ids = dead_creatures.to_h { |creature| [creature.id, Time.now] }
  @cw_last_kill_activity_at = nil
end

# Whether Lich counts this room as yours. Never waits: Lich holds the claim's
# lock from a room's <nav/> until its exits, and the character manager (CHECK
# IN) sends the first without the second. Lich::Claim.mine? waited there for
# good, and the window with it: nothing typed went out. A held lock is a room
# still arriving, so not yours yet.
def LodeCreatures.claim_owned_room?
  return false unless defined?(Lich::Claim) && Lich::Claim::Lock.try_lock

  begin
    Lich::Claim.instance_variable_get(:@mine) == true
  ensure
    Lich::Claim::Lock.unlock
  end
rescue StandardError
  false
end

def LodeCreatures.track_owned_room_kills(dead_creatures)
  LodeCreatures.ensure_runtime_state!
  return unless LodeCreatures.claim_owned_room?

  @cw_owned_room_kill_started_at ||= Time.now
  current_dead_ids = dead_creatures.map(&:id)

  dead_creatures.each do |creature|
    creature_id = creature.id
    next if @cw_counted_dead_creature_ids.key?(creature_id)

    @cw_counted_dead_creature_ids[creature_id] = Time.now
    @cw_owned_room_kill_count += 1
    LodeCreatures.register_kill_activity
  end

  @cw_counted_dead_creature_ids.delete_if { |creature_id, _| !current_dead_ids.include?(creature_id) }
end

def LodeCreatures.empyrean_creature?(name)
  n = name.to_s.downcase
  LodeCreatures::EMPYREAN_KILL_NAMES.any? { |target| n.include?(target) }
end

# *cwicon empyrean/*cwicon saucer -- custom_icons["empyrean"/"saucer"]
# overrides EMPYREAN_ICON/EMPYREAN_SINCE_CAPTAIN_ICON when set, falling
# back to the built-in default otherwise. Both return an already-safe XML
# numeric-entity string (see set_custom_icon!), never a raw literal
# character, so callers can drop the result straight into a label value
# with no further sanitizing.
def LodeCreatures.empyrean_icon
  LodeCreatures.custom_icons["empyrean"] || LodeCreatures::EMPYREAN_ICON
end

def LodeCreatures.empyrean_since_captain_icon
  LodeCreatures.custom_icons["saucer"] || LodeCreatures::EMPYREAN_SINCE_CAPTAIN_ICON
end

# Converts a raw UTF-8 emoji (or short string of them, e.g. a base emoji
# plus a variation selector) into the XML-numeric-entity form every other
# icon in this file already uses (e.g. "&#x1F47D;"), then persists it under
# `slot` ("empyrean"/"saucer"). Literal non-ASCII characters don't reliably
# survive a Saga dialog's value='' attribute -- see the identical reasoning
# on EMPYREAN_ICON and every LODE_SAGA_STATUS_ICONS_* table -- so the raw
# character a player pastes/clicks (e.g. from panelcontrol.lic's emoji
# picker) must be converted before it's ever stored or rendered. Returns
# the entity string on success, nil if `slot` isn't recognized or `emoji`
# has no characters to convert.
def LodeCreatures.set_custom_icon!(slot, emoji)
  return nil unless LodeCreatures::CUSTOM_ICON_SLOTS.include?(slot.to_s)

  entity = emoji.to_s.each_codepoint.map { |cp| "&#x#{cp.to_s(16).upcase};" }.join
  return nil if entity.empty?

  window_settings = LodeCreatures.load_window_settings
  LodeCreatures.custom_icons = LodeCreatures.custom_icons.merge(slot.to_s => entity)
  window_settings["creaturewindow"]["custom_icons"] = LodeCreatures.custom_icons
  LodeCreatures.save_window_settings(window_settings)
  entity
end

# *cwicon <slot> reset/default -- clears the override, reverting to the
# slot's built-in icon.
def LodeCreatures.reset_custom_icon!(slot)
  return false unless LodeCreatures::CUSTOM_ICON_SLOTS.include?(slot.to_s)
  return false unless LodeCreatures.custom_icons.key?(slot.to_s)

  window_settings = LodeCreatures.load_window_settings
  LodeCreatures.custom_icons = LodeCreatures.custom_icons.reject { |key, _| key == slot.to_s }
  window_settings["creaturewindow"]["custom_icons"] = LodeCreatures.custom_icons
  LodeCreatures.save_window_settings(window_settings)
  true
end

# True while the room title (e.g. "[Skyship, Deep Chambers]") includes
# "Skyship" -- per the user, only the flying-saucer "since last captain"
# counter is gated on this (it's specifically about the corridor-fighting
# phase between captain encounters); the permanent alien counter tracks
# every matching kill regardless of location.
def LodeCreatures.on_empyrean_skyship?
  # XMLData.room_title, not Room.current.title -- Room.current resolves
  # through Lich's static local map database (lib/common/map/map_gs.rb),
  # which the Hive Onslaught's Empyrean Skyship rooms are dynamically
  # instanced and never present in (confirmed: this was tried first and
  # broke the tracker entirely, since Room.current couldn't resolve these
  # rooms at all). XMLData.room_title is parsed live off the stream's own
  # subtitle every room change, independent of the map database, so it
  # stays accurate for unmapped/instanced content too.
  XMLData.room_title.to_s =~ /skyship/i ? true : false
rescue StandardError
  false
end

# Counts each matching dead creature exactly once (by ID), same
# dedup-by-ID technique as track_owned_room_kills, but its own independent
# counted-IDs set -- not gated on room claim, and never cleared by
# reset_kill_metrics_if_inactive, so it keeps counting across the whole
# Hive Onslaught event rather than resetting between kill lulls. Per the
# user: the alien counter tracks every matching kill anywhere, but the
# flying-saucer "since last captain" counter only counts kills made while
# on_empyrean_skyship? (it resets on every captain encounter's end -- see
# reset_empyrean_since_captain_count! -- which only ever makes sense
# aboard the skyship).
def LodeCreatures.track_empyrean_kills(dead_creatures)
  LodeCreatures.ensure_runtime_state!
  on_skyship = LodeCreatures.on_empyrean_skyship?

  dead_creatures.each do |creature|
    next unless LodeCreatures.empyrean_creature?(creature.name)

    unless @cw_empyrean_counted_ids.key?(creature.id)
      @cw_empyrean_counted_ids[creature.id] = true
      @cw_empyrean_kill_count += 1
    end

    # Same dead creature, but tracked in a separate dedup set so resetting
    # this counter (see reset_empyrean_since_captain_count!) never touches
    # the permanent alien-icon counter above.
    next unless on_skyship

    unless @cw_empyrean_since_captain_counted_ids.key?(creature.id)
      @cw_empyrean_since_captain_counted_ids[creature.id] = true
      @cw_empyrean_since_captain_kill_count += 1
    end
  end
end

# *cwonslaught counter's flying-saucer tracker -- fired from the
# DownstreamHook whenever a battle-worn Empyrean captain's encounter ends
# (flees or is killed -- see CAPTAIN_FLEE_PATTERN/CAPTAIN_DEFEATED_PATTERN),
# so it starts counting fresh for the next corridor-fighting phase.
def LodeCreatures.reset_empyrean_since_captain_count!
  LodeCreatures.ensure_runtime_state!
  @cw_empyrean_since_captain_counted_ids = {}
  @cw_empyrean_since_captain_kill_count = 0
end

# Resets BOTH Empyrean counters -- fired from parse_onslaught_text whenever
# the Gem Onslaught itself transitions from active to inactive (per the
# user), on the theory that once the whole event has ended there's nothing
# left to keep a running kill count toward. Pushes its own update_window
# rather than relying on the main loop's own before/after @cw_onslaught_active
# comparison (that comparison lives in the top-level loop, a different
# self/ivar table than parse_onslaught_text's LodeCreatures methods, so it
# never actually observes this change).
def LodeCreatures.reset_empyrean_counts!
  LodeCreatures.ensure_runtime_state!
  @cw_empyrean_counted_ids = {}
  @cw_empyrean_kill_count = 0
  LodeCreatures.reset_empyrean_since_captain_count!
  LodeCreatures.request_redraw
end

def LodeCreatures.calculate_owned_room_kpm
  LodeCreatures.ensure_runtime_state!
  kill_count = @cw_owned_room_kill_count.to_i
  return "N/A" if @cw_owned_room_kill_started_at.nil? || kill_count.zero?

  elapsed_minutes = (Time.now - @cw_owned_room_kill_started_at) / 60.0
  return "N/A" if elapsed_minutes <= 0

  format("%.2f (%d)", kill_count / elapsed_minutes, kill_count)
end

def LodeCreatures.update_target_kills(targets, dead)
  room = XMLData.room_count
  if @cw_ttk_room != room
    @cw_creature_timestamps.clear
    @cw_ttk_room = room
  end
  target_id = current_target_id_for_display
  target = targets.find { |npc| npc.id == target_id }
  @cw_creature_timestamps[target.id] ||= Time.now if target
  dead.each { |npc| track_creature_kill(npc.id, npc.name) }
  live_ids = targets.to_h { |npc| [npc.id, true] }
  @cw_creature_timestamps.delete_if { |id, _| !live_ids.key?(id) }
end

def LodeCreatures.track_creature_kill(creature_id, creature_name)
  LodeCreatures.ensure_runtime_state!
  return unless @cw_creature_timestamps[creature_id]

  time_alive = Time.now - @cw_creature_timestamps[creature_id]
  @cw_time_to_kill_list << time_alive

  @cw_last_kill_time = time_alive
  @cw_last_kill_name = creature_name
  LodeCreatures.register_kill_activity

  @cw_creature_timestamps.delete(creature_id)
  @cw_custom_status_cache.delete(creature_id)
  @cw_panic_until.delete(creature_id.to_s)
end

def LodeCreatures.sanitize_xml(value)
  value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("'", "&apos;").gsub('"', "&quot;")
end

# Parses the plain-text "gem onslaught" response into either the
# "not active, here's when the next one starts" state or the "active
# right now, here's where and how long" state. Each captured component is
# optional (days/hours/minutes for the countdown, hours/minutes/seconds
# for the active-remaining line) since the game only includes the units
# that are actually nonzero.
# The skyships crossing the sky are the game's own word that an Onslaught
# began; the ships departing, or the groaning metal, that one is over or
# about to be. Any of them asks the game again shortly, for the region and
# the time left or the next start.
LodeCreatures::ONSLAUGHT_WORDS = /blue-grey|metallic groans/.freeze # in every line below
LodeCreatures::ONSLAUGHT_ARRIVE = /\AFar (?:above (.+?)|overhead), three immense blue-grey (?:Empyrean )?skyships cut across the sky/.freeze
LodeCreatures::ONSLAUGHT_LEAVE = /\A(?:Far\ (?:above\ .+?|overhead),\ three\ immense\ blue-grey\ (?:Empyrean\ )?skyships\ (?:depart|pass\ by)\b|
                                      (?:Faint\ vibrations\ roll|A\ deep,\ uneasy\ thrum\ rolls)\ through\ the\ space\ around\ you,\ punctuated\ by\ weary\ metallic\ groans)/x.freeze
LodeCreatures::ONSLAUGHT_LENGTH = 4 * 3600 # how long one runs; the game answers 3:59 left just after a start
LodeCreatures::ONSLAUGHT_SAFETY = 3 * 3600 # asked at least this often, in case a GM moves one
LodeCreatures::ONSLAUGHT_MIN_GAP = 60 # never asked more often than this
LodeCreatures::ONSLAUGHT_AFTER = 60 # asked this long after the start or end time passes

def LodeCreatures.onslaught_minute(time) = Time.at((time.to_f / 60).round * 60)

def LodeCreatures.onslaught_heard(plain)
  if (m = plain.match(LodeCreatures::ONSLAUGHT_ARRIVE))
    @cw_onslaught_town = m[1].strip if m[1] # "Far overhead" does not say which
    # The start the game gave, when this is that one; else now.
    planned = @cw_onslaught_next_at
    # (A start still ahead is not this one: it began early, and now, to the
    # minute gone by, is the start.)
    @cw_onslaught_started_at ||= planned && planned <= Time.now + 60 && Time.now - planned < 3600 ? planned : Time.at(Time.now.to_i / 60 * 60)
    @cw_onslaught_active = true # on now, until the game says where and for how long
    @cw_onslaught_ask_at = Time.now + 20
  elsif plain.match?(LodeCreatures::ONSLAUGHT_LEAVE)
    @cw_onslaught_ask_at = Time.now + 20
  end
end

# When to send "gem onslaught" again: on the first pass, soon after the
# skyships come or go, a minute after the start or end time passes, and
# every LodeCreatures::ONSLAUGHT_SAFETY otherwise. Once known, the time is good until then.
def LodeCreatures.onslaught_ask_due?(now, last)
  return false if last && now - last < LodeCreatures::ONSLAUGHT_MIN_GAP
  return true if last.nil? || last.to_i.zero? || now - last >= LodeCreatures::ONSLAUGHT_SAFETY
  # A time set to ask again (after the skyships, or a missed answer) rules,
  # so a start or end gone by waits for it too: 2, 4, 8 minutes, not every minute.
  return now >= @cw_onslaught_ask_at if @cw_onslaught_ask_at
  return true if @cw_onslaught_active && @cw_onslaught_end_at && now >= @cw_onslaught_end_at + LodeCreatures::ONSLAUGHT_AFTER
  return true if @cw_onslaught_active == false && @cw_onslaught_next_at && now >= @cw_onslaught_next_at + LodeCreatures::ONSLAUGHT_AFTER

  false
end

# [start, finish, where] for the calendar, or nil before the game answered.
def LodeCreatures.onslaught_event
  if @cw_onslaught_active
    finish = @cw_onslaught_end_at || ((@cw_onslaught_started_at || Time.now) + LodeCreatures::ONSLAUGHT_LENGTH)
    start = @cw_onslaught_started_at || (finish - LodeCreatures::ONSLAUGHT_LENGTH)
    where = [@cw_onslaught_location, @cw_onslaught_town && "over #{@cw_onslaught_town}"].compact.join(', ')
    [start, finish, where]
  elsif @cw_onslaught_active == false && @cw_onslaught_next_at
    [@cw_onslaught_next_at, @cw_onslaught_next_at + LodeCreatures::ONSLAUGHT_LENGTH, '']
  end
end

def LodeCreatures.onslaught_active? = @cw_onslaught_active == true

def LodeCreatures.onslaught_signature = [@cw_onslaught_active, *Array(LodeCreatures.onslaught_event).map(&:to_s)]

def LodeCreatures.parse_onslaught_text(text)
  @cw_onslaught_ask_at = nil
  if text =~ /There is no Onslaught currently active\./i
    # Only an active->inactive transition resets the counters -- not every
    # poll while it's already inactive, and not the very first poll (where
    # @cw_onslaught_active starts as nil, not true).
    became_inactive = @cw_onslaught_active == true
    @cw_onslaught_active = false
    @cw_onslaught_location = nil
    @cw_onslaught_remaining = nil
    @cw_onslaught_end_at = nil
    @cw_onslaught_started_at = nil
    @cw_onslaught_town = nil
    LodeCreatures.reset_empyrean_counts! if became_inactive
    m = text.match(/\(\s*(?:(\d+)\s*days?,?\s*)?(?:(\d+)\s*hours?,?\s*)?(?:(\d+)\s*minutes?,?\s*)?(?:(\d+)\s*seconds?)?\s*from now\)/i)
    if m
      total = (m[1].to_i * 86400) + (m[2].to_i * 3600) + (m[3].to_i * 60) + m[4].to_i
      @cw_onslaught_next_at = LodeCreatures.onslaught_minute(Time.now + total) if total > 0
    end
  elsif text =~ /There is currently an Onslaught active somewhere around (.+?)\./i
    # The start: the time the game had given, when that was this one's;
    # else when the skyships were seen; else worked back from the end.
    scheduled = @cw_onslaught_next_at
    # (Not a time still ahead: then it began early, and the end says when.)
    @cw_onslaught_started_at ||= scheduled if scheduled && scheduled <= Time.now + 60 && Time.now - scheduled < LodeCreatures::ONSLAUGHT_LENGTH
    @cw_onslaught_active = true
    @cw_onslaught_location = Regexp.last_match(1)
    @cw_onslaught_next_at = nil
    m = text.match(/active for\s*(?:(\d+)\s*hours?,?\s*)?(?:(\d+)\s*minutes?,?\s*)?(?:(\d+)\s*seconds?)?\./i)
    if m
      @cw_onslaught_remaining = (m[1].to_i * 3600) + (m[2].to_i * 60) + m[3].to_i
      @cw_onslaught_end_at = LodeCreatures.onslaught_minute(Time.now + @cw_onslaught_remaining)
      @cw_onslaught_started_at ||= @cw_onslaught_end_at - LodeCreatures::ONSLAUGHT_LENGTH
    end
  end
end

# Active poll -- "gem onslaught" has no passively-tracked field the way
# checkbounty does, so this actively sends the command (silenced, like
# *exp refresh in exp_sagapanel.lic) and captures its response via a
# temporary DownstreamHook, swallowing only the specific status line it
# matched so it doesn't clutter the main window. Must run from the main
# loop's own thread (not from inside an UpstreamHook/DownstreamHook proc)
# since it uses put/silence_me/wait_until.
def LodeCreatures.refresh_onslaught!
  done = false
  seen_status = false
  hook_id = "lode_onslaught_capture"
  DownstreamHook.remove(hook_id) rescue nil
  DownstreamHook.add(hook_id, proc do |server_string|
    # Line by line: a story line LODE held back (a player's possible spell
    # prep) can come glued in front of the answer.
    pieces = server_string.split(/(?<=\n)/)
    kept = pieces.reject do |piece|
      plain = piece.gsub(/<[^>]*>/, '')
      # Both answers start their line, so a player who says the words is not taken for one.
      if !seen_status && plain =~ /\A\s*There is (?:no Onslaught currently active|currently an Onslaught active)/i
        LodeCreatures.parse_onslaught_text(plain)
        seen_status = true
      # "gem onslaught" always answers with exactly these two lines, the
      # status line above followed immediately by this one -- confirmed
      # against real logs. Without also swallowing it, this poll (see
      # onslaught_ask_due?) leaked
      # "Codices found this week: N/10" into the player's main window every
      # single time, since the hook used to remove itself the instant it saw
      # the status line, before this second line ever arrived. The match is
      # anchored at the start of the tag-stripped line and left open at the
      # end: a \z anchor broke on a stray trailing byte, and an unanchored
      # match let a player who SAYs the phrase swallow a line and end the
      # poll. Keep the \A on both answers.
      elsif seen_status && plain =~ /\A\s*Codices found this week: \d+\/\d+/i
        done = true
      else
        false
      end
    end
    DownstreamHook.remove(hook_id) if done
    next server_string if kept.size == pieces.size

    kept.empty? ? nil : kept.join
  end)
  silence_me
  put "gem onslaught"
  silence_me
  # Bounded, not a bare wait_until -- an unexpected/missing response
  # (disconnect, unrecognized wording, or a future format change that
  # never emits the Codices line) must not hang the main loop forever.
  deadline = Time.now + 5
  sleep 0.1 until done || Time.now >= deadline
  # No answer (a lag spike, the character busy): asked again in 2 minutes,
  # then 4, 8 and so on to half an hour, not only at the 3-hour check.
  if seen_status
    @cw_onslaught_misses = 0
  else
    @cw_onslaught_misses = @cw_onslaught_misses.to_i + 1
    @cw_onslaught_ask_at = Time.now + [120 * (2**(@cw_onslaught_misses - 1)), 1800].min
  end
rescue StandardError => e
  echo "LODE onslaught refresh error: #{e.message}"
ensure
  DownstreamHook.remove(hook_id) rescue nil
end
