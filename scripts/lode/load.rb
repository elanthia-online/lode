# The suite's files, in the order they load: a file may use what an earlier
# one defines while it loads. Every file is one stretch of the suite; add a
# new one here, beside what it belongs with.
module LodeFiles
  ORDER = %w[
    setup
    art/look_doll
    version
    session/entry
    art/doll
    art/drawn
    art/line
    parts/layers
    parts/status
    parts/people
    parts/effects
    parts/page
    parts/vitals
    parts/timers
    parts/roundtime
    parts/combat_stats
    parts/bigshot
    parts/inventory
    parts/inventory_manager
    parts/hotbars
    parts/hotbar_known
    parts/hotbar_icons
    parts/hotbar_edit
    parts/hotbar_keys
    parts/hotbar_view
    parts/hotbar_custom
    parts/arrangement
    parts/boards
    parts/render
    dialogs/box
    dialogs/pages
    parts/map
    art/packs
    parts/story
    feeds/messaging
    feeds/creature_rows
    feeds/creatures
    feeds/bounty
    feeds/bounty_turnin
    feeds/filters
    feeds/filter_stream
    feeds/timer_settings
    feeds/timer_bonuses
    feeds/timer_actions
    feeds/timer_view
    feeds/map
    feeds/char_manager
    feeds/combat_stats
    session/frontend
    state/carry_over
    state/settings
    dialogs/state
    dialogs/events
    dialogs/layouts
    dialogs/styles
    state/experience
    state/character
    state/filters
    state/timers
    input/commands
    state/creatures
    state/treasure
    feeds/speech
    state/arrangement
    story/parser
    story/quick_links
    story/disarm
    dialogs/training
    story/paint
    input/triggers
    input/macros
    input/verb_menus
    sound/reader
    sound/voice
    story/source
    sound/sounds
    input/prompt
    import/saga
    import/transfer
    import/wrayth
    import/files
    main
  ].freeze

  # Whether another copy of this script is running on the files loaded before.
  def self.in_use?
    Script.running.any? { |other| other.name == Script.current.name && !other.equal?(Script.current) }
  end

  # +load+ rather than +require+, so a restart picks up changed files.
  # @param dir [String] the folder holding the files
  # @return [void]
  def self.load_all(dir = __dir__)
    ORDER.each { |file| load File.join(dir, "#{file}.rb") }
  end
end
