# Creature list settings and rows.

# --- ecreature_sagapanel's logic, built in (see creatures_extract.rb) ----------
# Copied at build time from ecreature_sagapanel.lic v1.1: the creature statuses,
# hazards, Empyrean counters, onslaught poll and bounty steps and turn-ins, so
# the suite has them without the Saga panel. Edit them there and rebuild.
require 'yaml'
require 'tempfile'

module UberSuiteCreatures
  extend self
  SETTINGS_LOCK = Mutex.new
  REDRAW_LOCK = Mutex.new

  def self.request_redraw
    REDRAW_LOCK.synchronize { @redraw_pending = true }
  end

  def self.take_redraw_request
    REDRAW_LOCK.synchronize do
      pending = @redraw_pending
      @redraw_pending = false
      pending
    end
  end

  include Lich::Common if defined?(Lich::Common)
  BOUNTY_TURNIN_NPC_REGEX = /brother Barnstel|scarred Agarnil kris|healer|herbalist|merchant Kelph|famed baker Leaftoe|Akrash|old Mistress Lomara|dwarven clerk|dwarven guard|gem dealer|jeweler|Zirconia|town guard|Gate guard|Guard Corporal Rex|Guard Private Witlass|Corporal Sleetwood|sergeant|city guardsman|Guardsman|purser|Belle|furrier|Guild Taskmaster|sentry luthrek|fur trader Delosa|bramblefist|Halfwhistle|tavernkeeper|tavern|brindlestoat|Libram Greenleaf|Sparkfinger|Maraene|Bumbleberry|alchemist/i
  GEM_TURNIN_NPC_REGEX = /gem dealer|jeweler|brindlestoat|zirconia/i
  # Gem dealer replies, from logs: a sale is "The jeweler X takes the yellow
  # sapphire, gives it a careful examination and hands you 1,137 silver for
  # it."; refusals include "not buying anything this valuable today" and
  # "That's not quite my field".
  GEM_SELL_PAID_REGEX = /hands you [\d,]+ silvers?/i
  GEM_SELL_REPLY_REGEX = /hands you [\d,]+ silvers?|not buying anything|not quite my field|no use for|worthless|not interested|resell it again|What were you referring to|Sell what|I don't see/i
  TURNIN_GET_REGEX = /You remove|You pick up|You grab|You retrieve|You take|You need a free hand|already holding|Get what|What were you referring to/i
  BLOCKED_GEMSHOP_ROOM_IDS = [3845].freeze
  BLOCKED_GEMSHOP_UIDS = [3201285].freeze
  BLOCKED_GEMSHOP_TITLES = /Etaenia's Jewels/i
  GEMSHOP_UID_BY_TOWN = {
    "Cold River" => "u7503259",
  }.freeze
  # Some forage locations need a specific staging room visited first --
  # go2 can't path directly from the healer's room into the forage area
  # itself for these, so run_herb_bounty_workflow stops here before
  # handing off to zzherb.
  FORAGE_STAGING_UID_BY_LOCATION = {
    "moonsedge" => "u4577106",
  }.freeze
  BOUNTY_POLL_SECONDS = 1
  BOUNTY_WORKFLOW_STOP_SCRIPTS = %w[bigshot go2 eloot hunt3_v2].freeze
  # "gem onslaught" has no passively-tracked Lich-core field the way
  # checkbounty does -- it has to be actively sent and its plain-text
  # response captured, so this polls far less often than bounty (a
  # session lasts ~tens of minutes and the next-one countdown spans hours,
  # so 60s is still plenty fresh without spamming the command).
  ONSLAUGHT_POLL_SECONDS = 60

  # *cwtargetnext cycles through these modes in order:
  #   off        - original behavior: current target floats to its own row at the top
  #   numbers    - target stays in arrival-order sequence, tagged with its number, asterisked
  #   no_numbers - target stays in arrival-order sequence (asterisked), but numbers are hidden
  TARGET_NEXT_MODES = %w[off numbers no_numbers].freeze
  HAZARD_DISPLAY_MODES = %w[above between below_dead off].freeze
  SAGA_STATUS_MODES = %w[text unicode emoji].freeze
  # *cwflow cycles through these (or jumps directly, e.g. "*cwflow col"):
  #   row - creatures fill left-to-right first, then wrap top-to-bottom
  #         (*cwcol's count is the number of columns per row)
  #   col - creatures fill top-to-bottom first, then wrap left-to-right
  #         (*cwrow's count is the number of rows per column)
  GRID_FLOWS = %w[row col].freeze
  # *cwheaders cycles through these:
  #   text  - full "Creatures: N" / "Hazards: N" / "Dead Creatures: N" labels
  #   emoji - compact icon + bare count, combined onto one row
  #   off   - hidden entirely
  HEADER_MODES = %w[text emoji off].freeze
  # Translates Creature[]'s crtrStatus-driven canonical status names (see
  # CRTR_STATUS_FLAGS in lib/common/creature/creature_base.rb) to the words
  # creature_status_fix has always used for its icon-table lookups, so a
  # single label vocabulary works for both. Names absent here (disoriented,
  # kneeling, hovering, hidden) pass through unchanged -- they render as
  # plain text unless they have a direct icon-table entry.
  CRTR_STATUS_DISPLAY_MAP = {
    "immobilized" => "frozen",
    "sleeping"    => "unconscious",
    "calm"        => "calmed"
  }.freeze
  # *cwhp cycles through these modes in order:
  #   off  - no HP display
  #   text - live "###/### hp" readout (current/max, via Combat::Tracker),
  #          current target only
  #   bar  - a native Saga <skin name='healthBar'>-reskinned <progressBar>
  #          (see creature_hp_bar_xml), on EVERY creature in the grid
  TARGET_HP_MODES = %w[off text bar].freeze
  # *cwtargetid cycles through these. Emoji-mode only: marks the current
  # target with one icon to its left (not wrapped on both sides like the
  # "**name**" bolding used in text/unicode mode).
  TARGET_MARKER_ICONS = [
    "&#x2297;",  # U+2297 circled times
    "&#x2A01;",  # U+2A01 n-ary circled plus operator
    "&#x1F3AF;"  # U+1F3AF direct hit (target)
  ].freeze
  CREATURE_ROW_HEIGHT = 20
  CREATURE_COLUMN_WIDTH = 140
  HAZARD_COLUMN_WIDTH = 170
  # "bar" mode's HP bar spans the FULL column width with the name layered
  # on top (see creature_cell_xml_bar_layout), so a name wider than the
  # column would spill past the bar's edges -- unlike the old single-line
  # layout, which just let long names run past CREATURE_COLUMN_WIDTH.
  # Saga has no text-measurement API, so this is a rough per-character
  # pixel estimate (~7px/char at the default Saga font/zoom), clamped so
  # one absurdly long name can't blow the whole grid out.
  USC_NAME_CHAR_WIDTH = 7
  USC_NAME_PADDING = 16
  USC_DYNAMIC_COL_MAX = 260
  # Wide enough that the longest bounty status/action line fits on one line
  # at the default font size instead of wrapping -- wrapped text still only
  # gets a single CREATURE_ROW_HEIGHT of vertical space (fixed top=''
  # positioning doesn't account for wrap), so a wrap here overlaps whatever
  # renders next.
  BOUNTY_ROW_WIDTH = 460

  # Shared by the :dangerous/:kill bounty parsers below to pull just the
  # primary area name out of "...territory in Moonsedge near Icemule
  # Trace." -- stops at the first " near" clause (a lookahead, not consumed)
  # or the sentence's period, whichever comes first, instead of the old
  # "(?: near)?" (only optional immediately before the period) which let
  # "near Icemule Trace" ride along into the captured location.
  BOUNTY_LOCATION_PATTERN = /(?:activity|territory) (?:in|on the) (?:the )?(.+?)(?=\s+near\b|\.)/i.freeze

  # *cwcustom1's Empyrean kill counter (top-right of row 1, per the user) --
  # counts only these specific Hive Onslaught creatures, matched
  # case-insensitively against the creature's full descriptive name (so "a
  # masked goliath plunderer"/"the masked goliath plunderer" both match).
  # Not gated on Lich::Claim like the KPM room-kill counter, and never reset
  # by inactivity -- it's meant to keep counting across the whole event, not
  # just one room/session of kills.
  EMPYREAN_KILL_NAMES = [
    "masked goliath plunderer",
    "tawny armor-clad pegasus",
    "radiant-eyed goliath auramancer",
    "burly goliath engineer",
    "branded goliath diviner",
    "ghostly goliath plunderer",
    "ghostly goliath auramancer",
    "ghostly goliath engineer",
    "ghostly goliath diviner"
  ].freeze
  EMPYREAN_ICON = "&#x1F47D;" # U+1F47D alien

  # Second Empyrean counter, per the user: same kills as EMPYREAN_ICON above
  # (that tracker is untouched -- never resets), but this one resets to 0
  # every time an Empyrean captain encounter ends, tracking "kills since the
  # last captain" for the corridor-fighting phase between captain fights.
  # A captain encounter can end two ways, and the flavor text for each is
  # RANDOMIZED per encounter (confirmed against multiple real captain fights
  # -- an initial fixed-phrase flee pattern missed a later encounter that
  # used entirely different wording), so both patterns key off the common
  # thread across variants rather than one exact phrase, gender-agnostic
  # since the captain's pronoun (he/she) is also randomized per spawn:
  #   - flees through a portal, e.g. "takes a step back ... tears open a
  #     swirling portal of multicolored energy and steps back into it,
  #     disappearing from sight" or "staggers back ... rips open a
  #     rainbowed portal and dives into it, vanishing as the swirling
  #     colors engulf her form and wink away" -- always "captain" +
  #     "portal" + a disappear/vanish/wink-away/dive-into-it verb
  #   - is killed, which is itself TWO separate messages several real
  #     seconds apart (confirmed against Daena's own XML log -- 35 seconds
  #     between them in one fight, with unrelated combat/spell/dialog text
  #     in between): an immediate defeat line ("A look of surprise crosses
  #     a battle-worn Empyrean captain's face, utter disbelief at his own
  #     defeat lasting only moments before he collapses, ...") followed
  #     much later by the actual corpse-disintegration line ("form
  #     stretches and distorts ... fading away with a final shimmer,
  #     leaving nothing behind"). CAPTAIN_DEFEATED_PATTERN matches EITHER
  #     one -- resetting on the earlier "collapses" line is what actually
  #     matters (that's the real moment the fight ends), the later
  #     disintegration line matching too is just a harmless redundant
  #     reset, not a second required trigger.
  EMPYREAN_SINCE_CAPTAIN_ICON = "&#x1F6F8;" # U+1F6F8 flying saucer
  CAPTAIN_FLEE_PATTERN = /battle-worn Empyrean captain.*?portal.*?(?:disappearing from sight|vanishing|wink(?:s|ing)? away|dives? into it)/i.freeze
  CAPTAIN_DEFEATED_PATTERN = /battle-worn Empyrean captain.*?(?:collapses|fading away with a final shimmer|leaving nothing behind)/i.freeze

  # Panic never appears in <crtrStatus> or the room text, only in combat
  # messaging, so it's tracked per creature id off the RAW line (the id is
  # in the creature's <a exist=...> link). PANIC_MAX_SECONDS is a safety
  # expiry in case the "subsides" line is missed.
  PANIC_START_PATTERN = /exist="(\d+)"[^>]*>[^<]*<\/a>(?:<popBold\/>)? casts about wildly, too panicked to act/i.freeze
  PANIC_END_PATTERN = /exist="(\d+)"[^>]*>[^<]*<\/a>(?:<popBold\/>)? steadies as .{0,120}?panic subsides/i.freeze
  PANIC_MAX_SECONDS = 30

  # *cwicon <slot> <emoji> lets the player override specific icons without
  # editing the script -- currently just the two Empyrean counters (slots
  # "empyrean"/"saucer"), since those are the only icons this file doesn't
  # already offer a built-in alternative for via *cwstatus. Keys are the
  # slot name, values are already-converted XML numeric-entity strings (see
  # UberSuiteCreatures.set_custom_icon!) ready to drop straight into a label.
  CUSTOM_ICON_SLOTS = %w[empyrean saucer].freeze

  # *cwucs -- valid UCS attack types, matching Lich::Gemstone::Creature#ucs_tierup's
  # values verbatim (lib/gemstone/combat/defs/ucs.rb's TIERUP_PATTERN capture
  # group), lowercase. Only used to pick a random one for *cwtest.
  USC_UCS_ACTIONS = %w[jab punch grapple kick].freeze

  class << self
    attr_accessor :settings, :window_settings,
                  :display_bounty, :display_avg_ttk, :display_last_ttk, :display_kpm,
                  :display_claim, :target_next_mode, :hazard_display_mode, :saga_status_mode,
                  :target_hp_mode, :target_marker_index,
                  :grid_cols, :grid_rows, :grid_flow, :dead_inline,
                  :header_mode, :custom_layout1, :onslaught_timer_enabled, :onslaught_counter_enabled, :test_mode,
                  :custom_icons, :ucs_mode
  end
end

def UberSuiteCreatures.deep_merge_hash(base, override)
  base.merge(override) do |_k, base_val, override_val|
    if base_val.is_a?(Hash) && override_val.is_a?(Hash)
      UberSuiteCreatures.deep_merge_hash(base_val, override_val)
    else
      override_val
    end
  end
end

def UberSuiteCreatures.coerce_integer(value, min: nil, max: nil, allow_nil: false)
  return nil if allow_nil && value.nil?

  integer =
    case value
    when Integer then value
    when Float then value.to_i
    when String
      stripped = value.strip
      return nil if allow_nil && stripped.empty?
      Integer(stripped, 10)
    else
      return nil if allow_nil
      raise ArgumentError, "invalid integer value: #{value.inspect}"
    end

  integer = [integer, min].max if min
  integer = [integer, max].min if max
  integer
rescue ArgumentError, TypeError
  return nil if allow_nil

  raise
end

USC_DEFAULT_WINDOW_SETTINGS = {
  "creaturewindow" => {
    "grid_cols"                 => 2,
    "grid_rows"                 => 8,
    "grid_flow"                 => "row",
    "dead_inline"               => false,
    "display_avg_ttk"           => false,
    "display_last_ttk"          => false,
    "display_kpm"               => false,
    "display_bounty"            => true,
    "display_claim"             => true,
    "target_next_mode"          => "off",
    "hazard_display_mode"       => "above",
    "saga_status_mode"          => "unicode",
    "target_hp_mode"            => "off",
    "target_marker_index"       => 0,
    "ucs_mode"                  => false,
    "header_mode"               => "text",
    "custom_layout1"            => false,
    "onslaught_timer_enabled"   => false,
    "onslaught_counter_enabled" => false,
    "custom_icons"              => {}
  },
} unless defined?(USC_DEFAULT_WINDOW_SETTINGS)

def UberSuiteCreatures.sanitize_window_settings(settings)
  sanitized = UberSuiteCreatures.deep_merge_hash(USC_DEFAULT_WINDOW_SETTINGS, settings.is_a?(Hash) ? settings : {})
  cw = sanitized["creaturewindow"] = sanitized.fetch("creaturewindow").dup
  %w[
    display_bounty
    display_avg_ttk
    display_last_ttk
    display_kpm
    display_claim
    dead_inline
    custom_layout1
    onslaught_timer_enabled
    onslaught_counter_enabled
  ].each do |key|
    cw[key] = !!cw[key]
  end

  # Target-next mode: migrate the old boolean (true/false) to the new
  # three-way string, then make sure whatever's left is a known mode.
  case cw["target_next_mode"]
  when true
    cw["target_next_mode"] = "numbers"
  when false, nil
    cw["target_next_mode"] = "off"
  end
  cw["target_next_mode"] = "off" unless UberSuiteCreatures::TARGET_NEXT_MODES.include?(cw["target_next_mode"])

  cw["hazard_display_mode"] = cw["hazard_display_mode"].to_s
  cw["hazard_display_mode"] = "above" unless UberSuiteCreatures::HAZARD_DISPLAY_MODES.include?(cw["hazard_display_mode"])

  cw["saga_status_mode"] = cw["saga_status_mode"].to_s
  cw["saga_status_mode"] = "unicode" unless UberSuiteCreatures::SAGA_STATUS_MODES.include?(cw["saga_status_mode"])

  # Target HP mode: migrate the old boolean (display_target_hp true/false)
  # to the new three-way string, then make sure whatever's left is known.
  case cw["target_hp_mode"]
  when true
    cw["target_hp_mode"] = "text"
  when false, nil
    cw["target_hp_mode"] = cw.key?("display_target_hp") ? (cw["display_target_hp"] ? "text" : "off") : "off"
  end
  cw["target_hp_mode"] = "off" unless UberSuiteCreatures::TARGET_HP_MODES.include?(cw["target_hp_mode"])
  cw.delete("display_target_hp")

  cw["target_marker_index"] = UberSuiteCreatures.coerce_integer(cw["target_marker_index"], min: 0, max: UberSuiteCreatures::TARGET_MARKER_ICONS.size - 1, allow_nil: true) || 0

  # *cwicon overrides -- only known slots, only non-empty string values
  # survive; anything else (including a corrupt/foreign value type) is
  # dropped rather than raising, same rescue-and-rebuild spirit as the rest
  # of this method.
  icons = cw["custom_icons"].is_a?(Hash) ? cw["custom_icons"] : {}
  cw["custom_icons"] = icons.each_with_object({}) do |(slot, value), memo|
    next unless UberSuiteCreatures::CUSTOM_ICON_SLOTS.include?(slot.to_s)
    next unless value.is_a?(String) && !value.empty?

    memo[slot.to_s] = value
  end

  # Grid columns/rows (1-10 each). Falls back to the legacy single "columns"/
  # "single_column" settings for old configs, then drops them.
  cw["grid_cols"] = UberSuiteCreatures.coerce_integer(cw["grid_cols"], min: 1, max: 10, allow_nil: true)
  cw["grid_cols"] ||= UberSuiteCreatures.coerce_integer(cw["columns"], min: 1, max: 10, allow_nil: true) || (cw["single_column"] ? 1 : 2)
  cw["grid_rows"] = UberSuiteCreatures.coerce_integer(cw["grid_rows"], min: 1, max: 10, allow_nil: true) || 8
  cw.delete("columns")
  cw.delete("single_column")

  cw["grid_flow"] = cw["grid_flow"].to_s
  cw["grid_flow"] = "row" unless UberSuiteCreatures::GRID_FLOWS.include?(cw["grid_flow"])

  # Header display mode: migrate the old show_headers boolean (true/false)
  # to the new three-way string, then make sure whatever's left is known.
  if cw["header_mode"].nil?
    cw["header_mode"] = cw.key?("show_headers") ? (cw["show_headers"] ? "text" : "off") : "text"
  end
  cw["header_mode"] = cw["header_mode"].to_s
  cw["header_mode"] = "text" unless UberSuiteCreatures::HEADER_MODES.include?(cw["header_mode"])
  cw.delete("show_headers")

  sanitized
end

def UberSuiteCreatures.window_settings_path(name: Char.name)
  # Use $data_dir and XMLData.game for Lich data structure
  base_dir = "#{$data_dir}#{XMLData.game}/#{name}"
  Dir.mkdir("#{$data_dir}#{XMLData.game}") unless File.exist?("#{$data_dir}#{XMLData.game}")
  Dir.mkdir(base_dir) unless File.exist?(base_dir)
  File.join(base_dir, "lichwindows.yaml")
end

def UberSuiteCreatures.read_window_settings(filename)
  parsed = YAML.safe_load(File.read(filename), aliases: false)
  raise TypeError, "expected a settings mapping" unless parsed.is_a?(Hash)
  raise TypeError, "invalid creaturewindow section" if parsed.key?("creaturewindow") && !parsed["creaturewindow"].is_a?(Hash)

  parsed
rescue Errno::ENOENT
  nil
end

def UberSuiteCreatures.write_window_settings(filename, settings)
  Tempfile.create(["lichwindows-", ".tmp"], File.dirname(filename)) do |file|
    file.write(settings.to_yaml)
    file.close
    File.rename(file.path, filename)
  end
end

def UberSuiteCreatures.load_window_settings(name: Char.name)
  return unless name == Char.name

  filename = UberSuiteCreatures.window_settings_path(name: name)
  UberSuiteCreatures::SETTINGS_LOCK.synchronize do
    parsed = read_window_settings(filename)
    settings = sanitize_window_settings(parsed || {})
    write_window_settings(filename, settings) unless parsed
    settings
  end
rescue StandardError => e
  echo "Window settings: #{e.message}. Using defaults in memory."
  sanitize_window_settings({})
end

def UberSuiteCreatures.save_window_settings(settings, name: Char.name)
  filename = UberSuiteCreatures.window_settings_path(name: name)
  UberSuiteCreatures::SETTINGS_LOCK.synchronize do
    latest = read_window_settings(filename) || {}
    sanitize_window_settings(latest)
    latest["creaturewindow"] = sanitize_window_settings(settings).fetch("creaturewindow")
    write_window_settings(filename, latest)
  end
rescue StandardError => e
  echo "Window settings: save failed (#{e.message})."
end

# Set the grid column count (1-10, used when *cwflow is "row"), persist it,
# and refresh both windows. Returns the applied count.
def UberSuiteCreatures.apply_grid_cols(window_settings, n)
  n = UberSuiteCreatures.coerce_integer(n, min: 1, max: 10) || 2
  UberSuiteCreatures.grid_cols = n
  window_settings["creaturewindow"] ||= {}
  window_settings["creaturewindow"]["grid_cols"] = n
  UberSuiteCreatures.save_window_settings(window_settings)
  UberSuiteCreatures.request_redraw
  n
end

# Set the grid row count (1-10, used when *cwflow is "col"), persist it,
# and refresh both windows. Returns the applied count.
def UberSuiteCreatures.apply_grid_rows(window_settings, n)
  n = UberSuiteCreatures.coerce_integer(n, min: 1, max: 10) || 8
  UberSuiteCreatures.grid_rows = n
  window_settings["creaturewindow"] ||= {}
  window_settings["creaturewindow"]["grid_rows"] = n
  UberSuiteCreatures.save_window_settings(window_settings)
  UberSuiteCreatures.request_redraw
  n
end

# Reorders `items` for column-major rendering (top-to-bottom within a
# column first, then left-to-right to the next column) against a fixed
# row count, for use with a plain row-major each_slice(cols) renderer.
# Returns [ordered_items, cols] -- cols is derived from item count so
# every creature/hazard/dead-creature still gets shown (grid_rows caps
# rows per column, it never hides items).
def UberSuiteCreatures.column_major_order(items, rows)
  return [items, 1] if items.empty?

  rows = [rows.to_i, 1].max
  cols = (items.size.to_f / rows).ceil
  ordered = Array.new(rows * cols)
  items.each_with_index do |item, idx|
    col = idx / rows
    row = idx % rows
    ordered[(row * cols) + col] = item
  end
  [ordered.compact, cols]
end

# Applies *cwflow: "row" needs no reordering (each_slice(grid_cols) is
# already left-to-right-then-wrap), "col" reorders against grid_rows.
# Returns [ordered_items, cols] ready for items.each_slice(cols).
def UberSuiteCreatures.flow_grid(items)
  if UberSuiteCreatures.grid_flow == "col"
    UberSuiteCreatures.column_major_order(items, UberSuiteCreatures.grid_rows)
  else
    [items, [UberSuiteCreatures.grid_cols, 1].max]
  end
end

# Renders a single creature grid cell -- a live "target ##<id>" link for
# an alive creature, or a "loot ##<id>" link (via saga_dead_label) for a
# dead one (used when *cwdead keeps dead creatures inline). Shared by the
# live grid, the inline-dead-merged grid, and the separate dead-creature
# grid.
def UberSuiteCreatures.creature_cell_xml(id, creature, left, top, width, height, is_target)
  if creature.status.to_s.downcase == 'dead'
    noun = UberSuiteCreatures.with_sequence_number(creature.noun.to_s, creature.id)
    label = UberSuiteCreatures.saga_dead_label(UberSuiteCreatures.sanitize_xml(noun))
    return "<link id='#{id}' value='#{label}' cmd='loot ##{creature.id}' echo='loot ##{creature.id}' justify='bottom' left='#{left}' top='#{top}' width='#{width}' height='#{height}' />"
  end

  status = UberSuiteCreatures.creature_status_fix(creature.status, creature.name, creature.id)

  # "bar" and "text" modes each use their own 2-row layout -- see
  # creature_cell_xml_bar_layout / creature_cell_xml_text_layout. The
  # single-line layout below is only ever reached in "off" mode now.
  return UberSuiteCreatures.creature_cell_xml_bar_layout(id, creature, status, left, top, width, height, is_target) if UberSuiteCreatures.target_hp_mode == "bar"
  return UberSuiteCreatures.creature_cell_xml_text_layout(id, creature, status, left, top, width, height, is_target) if UberSuiteCreatures.target_hp_mode == "text"

  base_label = UberSuiteCreatures.saga_wrap_status(creature.noun, status)
  label_value = UberSuiteCreatures.with_sequence_number(base_label, creature.id)
  cmd = "target ##{creature.id}"
  display = UberSuiteCreatures.finalize_creature_label(label_value, is_target)
  name_left = !is_target && UberSuiteCreatures.riding?(creature.id) && $frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji' ? left + 22 : left
  name_width = width - (name_left - left)
  rider_xml = UberSuiteCreatures.riding_marker_xml(id, creature.id, left, top, height, cmd, is_target)
  "#{rider_xml}<link id='#{id}' value='#{display}' cmd='#{cmd}' echo='Targeting #{UberSuiteCreatures.sanitize_xml(creature.name)}' justify='bottom' left='#{name_left}' top='#{top}' width='#{name_width}' height='#{height}' />"
end

# *cwhp "text" mode grid cell, per the user: top row is the normal
# targeted-marker + name + status-icon single line (unchanged from the
# "off"-mode layout above), with the live "###/### hp" reading on its own
# row underneath instead of appended inline after the name (which is what
# made these overflow their columns for longer names/statuses). Row height
# is expected to already be doubled to fit both rows (see
# push_creatures_to_window) -- this function just draws within whatever
# height it's given, split evenly top/bottom.
def UberSuiteCreatures.creature_cell_xml_text_layout(id, creature, status, left, top, width, height, is_target)
  row_height = height / 2

  base_label = UberSuiteCreatures.saga_wrap_status(creature.noun, status)
  label_value = UberSuiteCreatures.with_sequence_number(base_label, creature.id)
  cmd = "target ##{creature.id}"
  display = UberSuiteCreatures.finalize_creature_label(label_value, is_target)
  name_left = !is_target && UberSuiteCreatures.riding?(creature.id) && $frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji' ? left + 22 : left
  name_width = width - (name_left - left)
  rider_xml = UberSuiteCreatures.riding_marker_xml(id, creature.id, left, top, row_height, cmd, is_target)
  name_xml = "#{rider_xml}<link id='#{id}' value='#{display}' cmd='#{cmd}' echo='Targeting #{UberSuiteCreatures.sanitize_xml(creature.name)}' justify='bottom' left='#{name_left}' top='#{top}' width='#{name_width}' height='#{row_height}' />"

  hp_line = UberSuiteCreatures.target_hp_line(creature)
  hp_xml = hp_line ? "<label id='#{id}_hp' value='#{UberSuiteCreatures.sanitize_xml(hp_line)}' justify='left' left='#{left}' top='#{top + row_height}' width='#{width}' height='#{row_height}' font='small' />" : ''

  "#{name_xml}#{hp_xml}"
end

# Horizontal gap left blank at the right edge of every bar-mode cell (per
# the user, "a little bit of cushion in between each creature") -- the bar/
# name/icon-row all draw at `width - USC_HP_BAR_GAP`, leaving this much
# empty space before the next column starts.
USC_HP_BAR_GAP = 5

# *cwhp "bar" mode grid cell, per the user: the HP bar (creature_hp_bar_xml)
# spans the FULL cell width with the creature's name centered on top of it
# (bar emitted first, name <link> after -- later elements draw over earlier
# ones, same ordering the target-marker icon already relies on), and status
# icons stack in their own row underneath instead of being appended to the
# name text -- target marker icon first (if this is the current target),
# then one icon per active status. Column width is expected to already be
# sized to fit the longest name in the current list (see
# dynamic_creature_col_width) and row height doubled to fit both rows (see
# push_creatures_to_window) -- this function just draws within whatever
# width/height it's given, split evenly top/bottom.
def UberSuiteCreatures.creature_cell_xml_bar_layout(id, creature, status, left, top, width, height, is_target)
  cmd = "target ##{creature.id}"
  row_height = height / 2
  content_width = width - UberSuiteCreatures::USC_HP_BAR_GAP

  name_label = UberSuiteCreatures.with_sequence_number(creature.noun.to_s, creature.id)
  name_display = UberSuiteCreatures.finalize_creature_name_only(name_label, is_target)

  hp_bar_xml = UberSuiteCreatures.creature_hp_bar_xml(id, creature, left, top, content_width, row_height)
  name_xml = "<link id='#{id}' value='#{name_display}' cmd='#{cmd}' echo='Targeting #{UberSuiteCreatures.sanitize_xml(creature.name)}' justify='center' left='#{left}' top='#{top}' width='#{content_width}' height='#{row_height}' />"
  icon_row_xml = UberSuiteCreatures.creature_status_icon_row_xml(id, status, is_target, left, top + row_height, content_width, row_height)

  "#{hp_bar_xml}#{name_xml}#{icon_row_xml}"
end

# Same bold-wrap/sanitize treatment as finalize_creature_label, minus the
# target-marker icon prepend -- in bar-mode's 2-row layout the marker moves
# into creature_status_icon_row_xml's icon row instead (per the user).
def UberSuiteCreatures.finalize_creature_name_only(label_value, is_target)
  label_value = "**#{label_value}**" if is_target && !($frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji')
  UberSuiteCreatures.saga_status_display(UberSuiteCreatures.sanitize_xml(label_value))
end

# Icon-only status row for bar-mode's 2-row grid cell. Target marker icon
# (emoji mode only, matching finalize_creature_label's existing emoji-only
# gate) comes first when `is_target`, then one icon per word in `status`
# that has an entry in the current saga_status_icon_table. Statuses with no
# icon entry for the active mode are dropped rather than shown as bare text
# -- there's no room for a text fallback in this compact row. Returns ''
# (not a blank label) when there's nothing to show, so callers can blindly
# concatenate the result.
def UberSuiteCreatures.creature_status_icon_row_xml(id, status, is_target, left, top, width, height)
  icons = []

  if is_target && $frontend == 'saga' && UberSuiteCreatures.saga_status_mode == 'emoji'
    icons << (UberSuiteCreatures::TARGET_MARKER_ICONS[UberSuiteCreatures.target_marker_index] || UberSuiteCreatures::TARGET_MARKER_ICONS.first)
  end

  table = UberSuiteCreatures.saga_status_icon_table
  if table && status
    status.to_s.split(' ').each do |word|
      table.each { |pattern, icon| icons << icon if word =~ pattern }
    end
  end

  return '' if icons.empty?

  "<label id='#{id}_icons' value='#{icons.uniq.join}' justify='left' left='#{left}' top='#{top}' width='#{width}' height='#{height}' />"
end

def UberSuiteCreatures.claim_label
  defined?(Lich::Claim) && Lich::Claim.mine? ? "True" : "False"
rescue StandardError
  "False"
end

def UberSuiteCreatures.claim_status_text
  display_claim ? " CLAIM: #{claim_label}" : ""
end

# *cwtest -- fake data for visually testing layouts (mainly *cwcustom1's
# 3-column redesign) without needing a real room full of creatures and
# hazards. Only needs id/noun/name/status/contents -- every real method
# called on a target/hazard elsewhere in this file (creature_status_fix,
# saga_wrap_status, with_sequence_number, riding?, etc.) only ever touches
# those. IDs start at a large negative offset so they can never collide
# with a real GameObj id.
USC_TEST_CREATURE = Struct.new(:id, :noun, :name, :status, :contents)

USC_TEST_STATUSES = [nil, nil, nil, "kneeling", "prone", "stunned", "webbed", "rooted", "held", "frozen", "calmed", "unconscious", "flying", "dead"].freeze
USC_TEST_CREATURE_NOUNS = %w[rat bat wolf ghast troll orc goblin spider snake bear lion tiger ogre imp wraith zombie skeleton golem harpy wyvern kobold].freeze
USC_TEST_HAZARD_NAMES = ["acidic cloud of mist", "glimmering boltstone apparatus", "pale hovering runestone", "unearthly silvery blue globe", "spiraling ghostly rift", "windy vortex", "gigantic sticky web", "swirling sandstorm", "black metal bomb", "black void", "raging whirlwind"].freeze

def UberSuiteCreatures.generate_test_data!
  @cw_test_targets = (1..24).map do |i|
    USC_TEST_CREATURE.new(-1000 - i, USC_TEST_CREATURE_NOUNS.sample, "test #{USC_TEST_CREATURE_NOUNS.sample} #{i}", USC_TEST_STATUSES.sample, [])
  end
  @cw_test_hazards = USC_TEST_HAZARD_NAMES.sample(3).map.with_index do |name, i|
    USC_TEST_CREATURE.new(-2000 - i, name, name, nil, [])
  end
  # XMLData.current_target_id reflects the real game, which never matches
  # a fake -1000-ish id, so *cwtest picks its own current target -- and a
  # fake UCS reading to go with it -- so *cwucs has something to render
  # while testing layouts.
  @cw_test_current_target_id = @cw_test_targets.first&.id
  @cw_test_ucs_position = [1, 2, 3].sample
  @cw_test_ucs_tierup = UberSuiteCreatures::USC_UCS_ACTIONS.sample
end

# Real current-target id everywhere except *cwtest, where XMLData's real
# value would never match one of the fake -1000-ish creature ids and the
# current-target row (and now the UCS row) would just never appear.
def UberSuiteCreatures.current_target_id_for_display
  return @cw_test_current_target_id if UberSuiteCreatures.test_mode

  XMLData.current_target_id
end

# Live UCS (position tier 1-3 / tierup vulnerability) for the current
# target, sourced from Lich::Gemstone::Creature's own tracking (populated
# by Combat::Tracker as "You have good positioning against..."/"Strike
# leaves foe vulnerable to a followup X attack!" lines are parsed) so this
# window never has to parse combat text itself. Returns nil (not a
# both-nil hash) whenever there's nothing to show, so callers can use a
# plain truthiness check.
def UberSuiteCreatures.ucs_data_for(target_creature)
  return nil unless target_creature

  if UberSuiteCreatures.test_mode
    return { position: @cw_test_ucs_position, tierup: @cw_test_ucs_tierup }
  end

  creature = Creature[target_creature.id] rescue nil
  return nil unless creature

  position = creature.ucs_position
  tierup = creature.ucs_tierup
  return nil unless position || tierup

  { position: position, tierup: tierup }
rescue StandardError
  nil
end

def UberSuiteCreatures.current_hazards
  return (@cw_test_hazards || []) if UberSuiteCreatures.test_mode

  GameObj.loot.select do |obj|
    obj.name &&
      obj.name !~ /disk/i &&
      obj.name =~ /\b(acidic cloud of mist|glimmering boltstone apparatus|pale hovering runestone|cloud|unearthly silvery blue globe|spiraling ghostly rift|sandstorm|vine|black metal bomb|black void|windy vortex|web|whirlwind)\b/i
  end
end
