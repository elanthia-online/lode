# What is in the room: statuses, health, kills and Onslaught.

# Centralizes the dead-creature lookup (previously inlined at every call
# site) so *cwtest's fake dead creatures show up everywhere real ones
# would -- GameObj.npcs returns nil (not []) when the room's registry is
# empty.
def UberSuiteCreatures.dead_creatures_now
  if UberSuiteCreatures.test_mode
    return (@cw_test_targets || []).select { |t| t.status.to_s.downcase == 'dead' }
  end

  (GameObj.npcs || []).select { |t| t.status.to_s.downcase == 'dead' }
end

# Same idea as dead_creatures_now, but the ALIVE half of *cwtest's fake
# pool -- everywhere GameObj.targets would normally be read.
def UberSuiteCreatures.current_targets_now
  if UberSuiteCreatures.test_mode
    return (@cw_test_targets || []).reject { |t| t.status.to_s.downcase == 'dead' }
  end

  GameObj.targets
end

def UberSuiteCreatures.hazards_enabled?
  UberSuiteCreatures.hazard_display_mode != "off"
end

def UberSuiteCreatures.load_settings!
  UberSuiteCreatures.settings = UberSuiteCreatures.load_window_settings
  UberSuiteCreatures.settings ||= UberSuiteCreatures.deep_merge_hash(USC_DEFAULT_WINDOW_SETTINGS, {})
  UberSuiteCreatures.window_settings = UberSuiteCreatures.settings["creaturewindow"] ||= {}
  UberSuiteCreatures.display_bounty   = UberSuiteCreatures.window_settings.fetch("display_bounty",   true) # default _on_ so you see an actual bounty line
  UberSuiteCreatures.display_avg_ttk  = UberSuiteCreatures.window_settings.fetch("display_avg_ttk",  false)
  UberSuiteCreatures.display_last_ttk = UberSuiteCreatures.window_settings.fetch("display_last_ttk", false)
  UberSuiteCreatures.display_kpm      = UberSuiteCreatures.window_settings.fetch("display_kpm",      false)
  UberSuiteCreatures.display_claim    = UberSuiteCreatures.window_settings.fetch("display_claim",    true)
  UberSuiteCreatures.target_next_mode = UberSuiteCreatures.window_settings.fetch("target_next_mode", "off")
  UberSuiteCreatures.hazard_display_mode = UberSuiteCreatures.window_settings.fetch("hazard_display_mode", "above")
  UberSuiteCreatures.saga_status_mode = UberSuiteCreatures.window_settings.fetch("saga_status_mode", "unicode")
  UberSuiteCreatures.target_hp_mode = UberSuiteCreatures.window_settings.fetch("target_hp_mode", "off")
  UberSuiteCreatures.target_marker_index = UberSuiteCreatures.window_settings.fetch("target_marker_index", 0)
  UberSuiteCreatures.ucs_mode = UberSuiteCreatures.window_settings.fetch("ucs_mode", false)
  UberSuiteCreatures.grid_cols        = UberSuiteCreatures.window_settings.fetch("grid_cols", 2)
  UberSuiteCreatures.grid_rows        = UberSuiteCreatures.window_settings.fetch("grid_rows", 8)
  UberSuiteCreatures.grid_flow        = UberSuiteCreatures.window_settings.fetch("grid_flow", "row")
  UberSuiteCreatures.dead_inline      = UberSuiteCreatures.window_settings.fetch("dead_inline", false)
  UberSuiteCreatures.header_mode      = UberSuiteCreatures.window_settings.fetch("header_mode", "text")
  UberSuiteCreatures.custom_layout1   = UberSuiteCreatures.window_settings.fetch("custom_layout1", false)
  UberSuiteCreatures.onslaught_timer_enabled = UberSuiteCreatures.window_settings.fetch("onslaught_timer_enabled", false)
  UberSuiteCreatures.onslaught_counter_enabled = UberSuiteCreatures.window_settings.fetch("onslaught_counter_enabled", false)
  UberSuiteCreatures.custom_icons = UberSuiteCreatures.window_settings.fetch("custom_icons", {})
end

def UberSuiteCreatures.ensure_runtime_state!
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
def UberSuiteCreatures.current_room_key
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
def UberSuiteCreatures.assign_sequence_numbers!(npcs)
  ensure_runtime_state!

  room_id = UberSuiteCreatures.current_room_key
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

def UberSuiteCreatures.sequence_number_for(id)
  ensure_runtime_state!
  @cw_creature_sequence[id]
end

# True for either inline mode ("numbers" or "no_numbers") -- i.e. whenever the
# current target should stay in its sequence slot instead of floating to top.
def UberSuiteCreatures.target_next_inline?
  UberSuiteCreatures.target_next_mode != "off"
end

# True only when arrival-order numbers should actually be displayed.
def UberSuiteCreatures.target_next_numbers?
  UberSuiteCreatures.target_next_mode == "numbers"
end

# Prefix a creature's display label with its arrival-order number, if known
# and if numbers are currently enabled. No-op (returns label unchanged)
# otherwise, so callers don't need to branch.
def UberSuiteCreatures.with_sequence_number(label, id)
  return label unless UberSuiteCreatures.target_next_numbers?
  seq = UberSuiteCreatures.sequence_number_for(id)
  seq ? "#{seq}#{label}" : label
end

# *cwhp "bar" mode column width: sized to fit the longest creature name
# (with sequence-number prefix) currently in `creatures`, so the full-width
# HP bar and the name layered on top of it (creature_cell_xml_bar_layout)
# don't spill past the column edge. See USC_NAME_CHAR_WIDTH's comment for
# why this is an estimate, not an exact measurement.
def UberSuiteCreatures.dynamic_creature_col_width(creatures)
  longest = creatures.map { |c| UberSuiteCreatures.with_sequence_number(c.noun.to_s, c.id).length }.max || 0
  width = (longest * UberSuiteCreatures::USC_NAME_CHAR_WIDTH) + UberSuiteCreatures::USC_NAME_PADDING
  width.clamp(UberSuiteCreatures::CREATURE_COLUMN_WIDTH, UberSuiteCreatures::USC_DYNAMIC_COL_MAX)
end

def UberSuiteCreatures.push_recent_line(line)
  UberSuiteCreatures.ensure_runtime_state!
  @cw_recent_lines << line
  @cw_recent_lines.shift if @cw_recent_lines.size > 25
end

# Returns true when the line changed a creature's panic state, so the caller
# can queue a redraw.
def UberSuiteCreatures.track_panic_line(line)
  UberSuiteCreatures.ensure_runtime_state!
  if (m = line.match(UberSuiteCreatures::PANIC_START_PATTERN))
    @cw_panic_until[m[1].to_s] = Time.now + UberSuiteCreatures::PANIC_MAX_SECONDS
    true
  elsif (m = line.match(UberSuiteCreatures::PANIC_END_PATTERN))
    !@cw_panic_until.delete(m[1].to_s).nil?
  else
    false
  end
end

def UberSuiteCreatures.panicked?(id)
  UberSuiteCreatures.ensure_runtime_state!
  return false unless id
  expires = @cw_panic_until[id.to_s]
  return false unless expires
  return true if Time.now < expires
  @cw_panic_until.delete(id.to_s)
  false
end

UberSuiteCreatures::CMD_QUEUE = Queue.new unless defined?(UberSuiteCreatures::CMD_QUEUE)

def UberSuiteCreatures.creature_status_fix(status, name = nil, id = nil)
  UberSuiteCreatures.ensure_runtime_state!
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
  crtr_statuses = UberSuiteCreatures.crtr_status_list(id)

  all_statuses = crtr_statuses.dup
  all_statuses << text_status if text_status
  all_statuses << "panic" if UberSuiteCreatures.panicked?(id)
  all_statuses.concat(custom_statuses)
  all_statuses = all_statuses.compact.uniq
  all_statuses.empty? ? nil : all_statuses.join(" ")
end

# Live crtrStatus-driven status list for a creature (see
# CRTR_STATUS_DISPLAY_MAP), translated to creature_status_fix's icon-table
# vocabulary. Returns [] when there's no id or no matching Creature record.
def UberSuiteCreatures.crtr_status_list(id)
  return [] unless id

  creature = Creature[id] rescue nil
  return [] unless creature

  (creature.statuses || []).map { |s| UberSuiteCreatures::CRTR_STATUS_DISPLAY_MAP[s] || s }
end

# Values are XML numeric character references (not raw UTF-8 literals).
# Raw non-ASCII bytes embedded directly in a dialog control's value=''
# attribute don't survive Saga's dialog-control rendering intact; numeric
# character references are plain ASCII text that any XML-ish parser decodes
# reliably, same idea as how sanitize_xml already escapes & < > ' " for
# these same attributes.
USC_SAGA_STATUS_ICONS_UNICODE = {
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

USC_SAGA_STATUS_ICONS_EMOJI = {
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

USC_SAGA_DEAD_ICON_EMOJI = "&#x1F480;" # U+1F480 skull

def UberSuiteCreatures.saga_status_icon_table
  case UberSuiteCreatures.saga_status_mode
  when "emoji"
    USC_SAGA_STATUS_ICONS_EMOJI
  when "unicode"
    USC_SAGA_STATUS_ICONS_UNICODE
  else
    nil
  end
end

# Saga renders these numeric XML entities when the header is in emoji mode.
USC_HEADER_ICONS_SAGA = {
  hazards: "&#x26A0;&#xFE0F; ",
  dead: "&#x1F480; ",
  creatures: "&#x1F400; "
}.freeze

# Native/Saga dialog header icon -- "" unless this is actually a Saga
# client (the numeric-entity technique only works there; Wrayth/Stormfront
# would show the literal "&#x..." text). Only ever called from the *cwheaders
# "emoji" mode path, so no separate mode gate is needed here.
def UberSuiteCreatures.header_icon(kind)
  return "" unless $frontend == 'saga'

  UberSuiteCreatures::USC_HEADER_ICONS_SAGA[kind] || ""
end

# Icon + bare count, no label text or colon -- the combined-header-row
# format from *cwheaders' 3+-column layout, reused as-is by *cwcustom1.
def UberSuiteCreatures.combined_header_value(count, icon_kind)
  "#{UberSuiteCreatures.header_icon(icon_kind)}#{count}"
end

# Saga-panel-only status text -> XML-numeric-entity substitution, gated by
# UberSuiteCreatures.saga_status_mode ("text"/"unicode"/"emoji", cycled via
# *cwstatus). Apply this after sanitize_xml so the entities stay intact.
def UberSuiteCreatures.saga_status_display(sanitized_text)
  return sanitized_text if sanitized_text.nil? || $frontend != 'saga'

  table = UberSuiteCreatures.saga_status_icon_table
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
def UberSuiteCreatures.saga_dead_label(sanitized_text)
  return sanitized_text if sanitized_text.nil? || $frontend != 'saga'
  return sanitized_text unless UberSuiteCreatures.saga_status_mode == "emoji"

  "#{USC_SAGA_DEAD_ICON_EMOJI}#{sanitized_text}"
end

# Enables the shared Combat::Tracker damage/UCS feed (lib/gemstone/combat)
# when *cwhp or *cwucs needs it, so current_hp/hp_percent reflect actual
# damage (instead of always reading full health) and Creature[id]'s
# ucs_position/ucs_tierup actually get populated. Combat::Tracker is a
# single per-character toggle shared with other scripts (e.g.
# eo_creaturebar.lic), so this only turns it ON when needed -- it's never
# turned back off from here, since other scripts/windows may also depend
# on it staying enabled.
def UberSuiteCreatures.ensure_hp_tracking!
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
    UberSuiteCreatures.request_redraw if UberSuiteCreatures.target_hp_mode != "off"
  end

  return if Combat::Tracker.enabled?

  Combat::Tracker.enable!
  respond "Creaturewindow: enabled Combat::Tracker damage/UCS tracking (needed for *cwhp/*cwucs)."
rescue StandardError => e
  respond "Creaturewindow: could not enable Combat::Tracker (#{e.message})."
end

# `gameobj` is a GameObj entry (from GameObj.targets), which has no HP data
# of its own, so this looks up the matching Creature[] record.
def UberSuiteCreatures.target_hp_creature(gameobj)
  return nil unless gameobj

  Creature[gameobj.id] rescue nil
end

# Live "###/### hp" readout (current/max) for the current target, driven by
# Combat::Tracker's damage tracking (see ensure_hp_tracking!). Returns nil
# when there's no Creature record or its max_hp isn't known.
def UberSuiteCreatures.target_hp_line(gameobj)
  creature = UberSuiteCreatures.target_hp_creature(gameobj)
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
USC_HP_BAR_SKIN = 'healthBar'

def UberSuiteCreatures.creature_hp_bar_xml(id, creature, left, top, width, height)
  return '' unless UberSuiteCreatures.target_hp_mode == "bar"

  hp_creature = UberSuiteCreatures.target_hp_creature(creature)
  max_hp = hp_creature&.max_hp
  return '' unless max_hp && max_hp > 0

  bar_id = "cwhp_#{id}"
  "<skin id='cwhps_#{id}' name='#{UberSuiteCreatures::USC_HP_BAR_SKIN}' controls='#{bar_id}' " \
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
def UberSuiteCreatures.append_target_ucs_row(output, target_creature, left, top, width, row_height)
  return [output, top] unless UberSuiteCreatures.ucs_mode && target_creature

  ucs = UberSuiteCreatures.ucs_data_for(target_creature)
  return [output, top] unless ucs

  show_headers = UberSuiteCreatures.header_mode != "off"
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
def UberSuiteCreatures.saga_wrap_status(name, status)
  return name.to_s if status.nil?
  return "#{name} #{status}" if $frontend == 'saga' && UberSuiteCreatures.saga_status_mode != 'text'

  "#{name} (#{status})"
end

# Builds the final <link> value='' contents for a creature label: applies
# saga status-icon substitution, then (when is_target) marks it as the
# current target -- "**label**" bolding in text/unicode mode, or a single
# left-side icon (*cwtargetid) in Saga emoji mode instead of wrapping both
# sides. The icon has to be added AFTER sanitize_xml/status-icon
# substitution, since it's an XML numeric entity that sanitize_xml would
# otherwise escape (same reason saga_status_display runs post-sanitize).
def UberSuiteCreatures.finalize_creature_label(label_value, is_target)
  emoji_target = is_target && $frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji'
  label_value = "**#{label_value}**" if is_target && !emoji_target

  display = UberSuiteCreatures.saga_status_display(UberSuiteCreatures.sanitize_xml(label_value))

  if emoji_target
    icon = UberSuiteCreatures::TARGET_MARKER_ICONS[UberSuiteCreatures.target_marker_index] || UberSuiteCreatures::TARGET_MARKER_ICONS.first
    display = "#{icon}#{display}"
  end

  display
end

def UberSuiteCreatures.riding?(creature_id)
  creature = Creature[creature_id] rescue nil
  creature&.crtr_flag?(:rider) == true
end

def UberSuiteCreatures.riding_marker_xml(id_prefix, creature_id, left, top, row_height, cmd, is_target = false)
  return "" unless $frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji'
  return "" if is_target
  return "" unless UberSuiteCreatures.riding?(creature_id)

  marker_height = [row_height / 2 + 2, 1].max
  mammoth = "&#x1F9A3;"
  first_id = "#{id_prefix}_rider_top"
  second_id = "#{id_prefix}_rider_bottom"
  marker = "<link id='#{first_id}' value='#{mammoth}' cmd='#{cmd}' echo='Riding' justify='left' left='#{left}' top='#{top}' width='20' height='#{marker_height}' />"
  marker << "<link id='#{second_id}' value='#{mammoth}' cmd='#{cmd}' echo='Riding' justify='left' left='#{left}' top='#{top + marker_height}' width='20' height='#{marker_height}' />"
  marker
end

def UberSuiteCreatures.calculate_avg_ttk
  UberSuiteCreatures.ensure_runtime_state!
  return "N/A" if @cw_time_to_kill_list.empty?
  avg_ttk = @cw_time_to_kill_list.sum / @cw_time_to_kill_list.size
  format("%.2f sec", avg_ttk)
end

def UberSuiteCreatures.register_kill_activity
  UberSuiteCreatures.ensure_runtime_state!
  @cw_last_kill_activity_at = Time.now
end

def UberSuiteCreatures.reset_kill_metrics_if_inactive(dead_creatures, inactivity_seconds: 300)
  UberSuiteCreatures.ensure_runtime_state!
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

def UberSuiteCreatures.claim_owned_room?
  defined?(Lich::Claim) && Lich::Claim.mine?
rescue StandardError
  false
end

def UberSuiteCreatures.track_owned_room_kills(dead_creatures)
  UberSuiteCreatures.ensure_runtime_state!
  return unless UberSuiteCreatures.claim_owned_room?

  @cw_owned_room_kill_started_at ||= Time.now
  current_dead_ids = dead_creatures.map(&:id)

  dead_creatures.each do |creature|
    creature_id = creature.id
    next if @cw_counted_dead_creature_ids.key?(creature_id)

    @cw_counted_dead_creature_ids[creature_id] = Time.now
    @cw_owned_room_kill_count += 1
    UberSuiteCreatures.register_kill_activity
  end

  @cw_counted_dead_creature_ids.delete_if { |creature_id, _| !current_dead_ids.include?(creature_id) }
end

def UberSuiteCreatures.empyrean_creature?(name)
  n = name.to_s.downcase
  UberSuiteCreatures::EMPYREAN_KILL_NAMES.any? { |target| n.include?(target) }
end

# *cwicon empyrean/*cwicon saucer -- custom_icons["empyrean"/"saucer"]
# overrides EMPYREAN_ICON/EMPYREAN_SINCE_CAPTAIN_ICON when set, falling
# back to the built-in default otherwise. Both return an already-safe XML
# numeric-entity string (see set_custom_icon!), never a raw literal
# character, so callers can drop the result straight into a label value
# with no further sanitizing.
def UberSuiteCreatures.empyrean_icon
  UberSuiteCreatures.custom_icons["empyrean"] || UberSuiteCreatures::EMPYREAN_ICON
end

def UberSuiteCreatures.empyrean_since_captain_icon
  UberSuiteCreatures.custom_icons["saucer"] || UberSuiteCreatures::EMPYREAN_SINCE_CAPTAIN_ICON
end

# Converts a raw UTF-8 emoji (or short string of them, e.g. a base emoji
# plus a variation selector) into the XML-numeric-entity form every other
# icon in this file already uses (e.g. "&#x1F47D;"), then persists it under
# `slot` ("empyrean"/"saucer"). Literal non-ASCII characters don't reliably
# survive a Saga dialog's value='' attribute -- see the identical reasoning
# on EMPYREAN_ICON and every USC_SAGA_STATUS_ICONS_* table -- so the raw
# character a player pastes/clicks (e.g. from panelcontrol.lic's emoji
# picker) must be converted before it's ever stored or rendered. Returns
# the entity string on success, nil if `slot` isn't recognized or `emoji`
# has no characters to convert.
def UberSuiteCreatures.set_custom_icon!(slot, emoji)
  return nil unless UberSuiteCreatures::CUSTOM_ICON_SLOTS.include?(slot.to_s)

  entity = emoji.to_s.each_codepoint.map { |cp| "&#x#{cp.to_s(16).upcase};" }.join
  return nil if entity.empty?

  window_settings = UberSuiteCreatures.load_window_settings
  UberSuiteCreatures.custom_icons = UberSuiteCreatures.custom_icons.merge(slot.to_s => entity)
  window_settings["creaturewindow"]["custom_icons"] = UberSuiteCreatures.custom_icons
  UberSuiteCreatures.save_window_settings(window_settings)
  entity
end

# *cwicon <slot> reset/default -- clears the override, reverting to the
# slot's built-in icon.
def UberSuiteCreatures.reset_custom_icon!(slot)
  return false unless UberSuiteCreatures::CUSTOM_ICON_SLOTS.include?(slot.to_s)
  return false unless UberSuiteCreatures.custom_icons.key?(slot.to_s)

  window_settings = UberSuiteCreatures.load_window_settings
  UberSuiteCreatures.custom_icons = UberSuiteCreatures.custom_icons.reject { |key, _| key == slot.to_s }
  window_settings["creaturewindow"]["custom_icons"] = UberSuiteCreatures.custom_icons
  UberSuiteCreatures.save_window_settings(window_settings)
  true
end

# True while the room title (e.g. "[Skyship, Deep Chambers]") includes
# "Skyship" -- per the user, only the flying-saucer "since last captain"
# counter is gated on this (it's specifically about the corridor-fighting
# phase between captain encounters); the permanent alien counter tracks
# every matching kill regardless of location.
def UberSuiteCreatures.on_empyrean_skyship?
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
def UberSuiteCreatures.track_empyrean_kills(dead_creatures)
  UberSuiteCreatures.ensure_runtime_state!
  on_skyship = UberSuiteCreatures.on_empyrean_skyship?

  dead_creatures.each do |creature|
    next unless UberSuiteCreatures.empyrean_creature?(creature.name)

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
def UberSuiteCreatures.reset_empyrean_since_captain_count!
  UberSuiteCreatures.ensure_runtime_state!
  @cw_empyrean_since_captain_counted_ids = {}
  @cw_empyrean_since_captain_kill_count = 0
end

# Resets BOTH Empyrean counters -- fired from parse_onslaught_text whenever
# the Gem Onslaught itself transitions from active to inactive (per the
# user), on the theory that once the whole event has ended there's nothing
# left to keep a running kill count toward. Pushes its own update_window
# rather than relying on the main loop's own before/after @cw_onslaught_active
# comparison (that comparison lives in the top-level loop, a different
# self/ivar table than parse_onslaught_text's UberSuiteCreatures methods, so it
# never actually observes this change).
def UberSuiteCreatures.reset_empyrean_counts!
  UberSuiteCreatures.ensure_runtime_state!
  @cw_empyrean_counted_ids = {}
  @cw_empyrean_kill_count = 0
  UberSuiteCreatures.reset_empyrean_since_captain_count!
  UberSuiteCreatures.request_redraw
end

def UberSuiteCreatures.calculate_owned_room_kpm
  UberSuiteCreatures.ensure_runtime_state!
  kill_count = @cw_owned_room_kill_count.to_i
  return "N/A" if @cw_owned_room_kill_started_at.nil? || kill_count.zero?

  elapsed_minutes = (Time.now - @cw_owned_room_kill_started_at) / 60.0
  return "N/A" if elapsed_minutes <= 0

  format("%.2f (%d)", kill_count / elapsed_minutes, kill_count)
end

def UberSuiteCreatures.update_target_kills(targets, dead)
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

def UberSuiteCreatures.track_creature_kill(creature_id, creature_name)
  UberSuiteCreatures.ensure_runtime_state!
  return unless @cw_creature_timestamps[creature_id]

  time_alive = Time.now - @cw_creature_timestamps[creature_id]
  @cw_time_to_kill_list << time_alive

  @cw_last_kill_time = time_alive
  @cw_last_kill_name = creature_name
  UberSuiteCreatures.register_kill_activity

  @cw_creature_timestamps.delete(creature_id)
  @cw_custom_status_cache.delete(creature_id)
  @cw_panic_until.delete(creature_id.to_s)
end

def UberSuiteCreatures.sanitize_xml(value)
  value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("'", "&apos;").gsub('"', "&quot;")
end

# Parses the plain-text "gem onslaught" response into either the
# "not active, here's when the next one starts" state or the "active
# right now, here's where and how long" state. Each captured component is
# optional (days/hours/minutes for the countdown, hours/minutes/seconds
# for the active-remaining line) since the game only includes the units
# that are actually nonzero.
def UberSuiteCreatures.parse_onslaught_text(text)
  if text =~ /There is no Onslaught currently active\./i
    # Only an active->inactive transition resets the counters -- not every
    # poll while it's already inactive, and not the very first poll (where
    # @cw_onslaught_active starts as nil, not true).
    became_inactive = @cw_onslaught_active == true
    @cw_onslaught_active = false
    @cw_onslaught_location = nil
    @cw_onslaught_remaining = nil
    UberSuiteCreatures.reset_empyrean_counts! if became_inactive
    m = text.match(/\(\s*(?:(\d+)\s*days?,?\s*)?(?:(\d+)\s*hours?,?\s*)?(?:(\d+)\s*minutes?,?\s*)?(?:(\d+)\s*seconds?)?\s*from now\)/i)
    if m
      total = (m[1].to_i * 86400) + (m[2].to_i * 3600) + (m[3].to_i * 60) + m[4].to_i
      @cw_onslaught_next_at = Time.now + total if total > 0
    end
  elsif text =~ /There is currently an Onslaught active somewhere around (.+?)\./i
    @cw_onslaught_active = true
    @cw_onslaught_location = Regexp.last_match(1)
    @cw_onslaught_next_at = nil
    m = text.match(/active for\s*(?:(\d+)\s*hours?,?\s*)?(?:(\d+)\s*minutes?,?\s*)?(?:(\d+)\s*seconds?)?\./i)
    if m
      @cw_onslaught_remaining = (m[1].to_i * 3600) + (m[2].to_i * 60) + m[3].to_i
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
def UberSuiteCreatures.refresh_onslaught!
  done = false
  seen_status = false
  hook_id = "ubersuite_onslaught_capture"
  DownstreamHook.remove(hook_id) rescue nil
  DownstreamHook.add(hook_id, proc do |server_string|
    plain = server_string.gsub(/<[^>]*>/, '')
    # Both answers start their line, so a player who says the words is not taken for one.
    if !seen_status && plain =~ /\A\s*There is (?:no Onslaught currently active|currently an Onslaught active)/i
      UberSuiteCreatures.parse_onslaught_text(plain)
      seen_status = true
      next(nil)
    # "gem onslaught" always answers with exactly these two lines, the
    # status line above followed immediately by this one -- confirmed
    # against real logs. Without also swallowing it, this poll (every
    # ONSLAUGHT_POLL_SECONDS while *cwonslaught timer is on) leaked
    # "Codices found this week: N/10" into the player's main window every
    # single time, since the hook used to remove itself the instant it saw
    # the status line, before this second line ever arrived. The match is
    # anchored at the start of the tag-stripped line and left open at the
    # end: a \z anchor broke on a stray trailing byte, and an unanchored
    # match let a player who SAYs the phrase swallow a line and end the
    # poll. Keep the \A on both answers.
    elsif seen_status && plain =~ /\A\s*Codices found this week: \d+\/\d+/i
      DownstreamHook.remove(hook_id)
      done = true
      next(nil)
    end
    server_string
  end)
  silence_me
  put "gem onslaught"
  silence_me
  # Bounded, not a bare wait_until -- an unexpected/missing response
  # (disconnect, unrecognized wording, or a future format change that
  # never emits the Codices line) must not hang the main loop forever.
  deadline = Time.now + 5
  sleep 0.1 until done || Time.now >= deadline
rescue StandardError => e
  echo "UberSuite onslaught refresh error: #{e.message}"
ensure
  DownstreamHook.remove(hook_id) rescue nil
end

# [header, detail] text for *cwonslaught timer -- shared by *cwcustom1's
# own layout and the normal (non-custom1) panel, so both render the exact
# same thing. [nil, nil] whenever the toggle is off, or on but @cw_onslaught_*
# hasn't been polled yet (nil until the first refresh_onslaught! -- see
# ONSLAUGHT_POLL_SECONDS in the main loop, which now polls regardless of
# *cwcustom1, only gated on this same toggle).
#
# No explicit timezone conversion needed for the "next onslaught" time
# despite the game's own message being Elanthian/Eastern-flavored text
# ("Day of the Huntress, Phoenatos 28th at 18:43 elven time") -- that
# absolute clock string is never parsed. refresh_onslaught! only reads the
# RELATIVE countdown in the same sentence ("... from now)") and adds those
# seconds to Time.now, which is already this system's local time regardless
# of what zone the server itself runs on, the same way a stopwatch reads
# correctly no matter what timezone you're in. Per the user, displayed as
# 12-hour clock time, not military.
def UberSuiteCreatures.onslaught_texts
  return [nil, nil] unless UberSuiteCreatures.onslaught_timer_enabled

  if @cw_onslaught_active
    header = "#{@cw_onslaught_location} Onslaught"
    detail = nil
    if @cw_onslaught_remaining
      hours = @cw_onslaught_remaining / 3600
      minutes = (@cw_onslaught_remaining % 3600) / 60
      detail = hours > 0 ? "Active for #{hours}h #{minutes}m" : "Active for #{minutes}m"
    end
    [header, detail]
  elsif @cw_onslaught_active == false
    ["Next Onslaught", @cw_onslaught_next_at ? @cw_onslaught_next_at.strftime("%-I:%M %p on %a %-m/%-d") : nil]
  else
    [nil, nil]
  end
end
