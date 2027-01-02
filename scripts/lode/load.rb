# The suite's files, in the order they load: a file may use what an earlier
# one defines while it loads. Every file is one stretch of the suite; add a
# new one here, beside what it belongs with.
module LodeFiles
  ORDER = %w[
    setup
    art/hair_styles
    art/look_doll
    version
    session/entry
    art/doll
    art/drawn
    art/line
    art/packs
    art/traced
    art/app_icon
    parts/layers
    parts/status
    parts/people
    parts/effects
    parts/page
    parts/hazard_corner
    parts/battle
    parts/battle_side
    parts/battle_map
    parts/vitals
    parts/bar_look
    parts/timers
    parts/roundtime
    parts/combat_stats
    parts/bigshot
    parts/calendar
    parts/inventory_live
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
    parts/access
    parts/map
    parts/map_window
    parts/tabs
    parts/story
    parts/simple
    parts/simple_menus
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
    feeds/map_exits
    feeds/map_words
    feeds/char_manager
    feeds/combat_stats
    feeds/acts
    feeds/sent
    feeds/loot
    feeds/battle
    feeds/group
    feeds/track
    feeds/bleed
    feeds/creature_art
    feeds/custom_art
    feeds/map_pack
    feeds/calendar_engine
    feeds/calendar
    session/frontend
    state/carry_over
    state/settings
    dialogs/state
    dialogs/settings_more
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
    state/tabs
    story/parser
    story/quick_links
    story/disarm
    dialogs/training
    story/paint
    input/triggers
    input/saga_scripts
    input/macros
    input/verb_menus
    sound/reader
    sound/voice
    story/source
    sound/sounds
    input/prompt
    state/access
    import/saga
    import/saga_layout
    import/saga_look
    import/transfer
    import/buttons
    import/wrayth
    import/warnings
    import/files
    import/window
    session/early
    main
  ].freeze

  # Whether another copy of this script is running on the files loaded before.
  def self.in_use?
    Script.running.any? { |other| other.name == Script.current.name && !other.equal?(Script.current) }
  end

  # The installer's mark while it swaps the files in, and how long (seconds)
  # a mark is believed: one older than that was left by an install cut short.
  BUSY = '.installing'.freeze
  BUSY_FOR = 60
  BUSY_WAIT = 15

  # Whether an update is swapping the files in right now.
  # @param dir [String] the folder holding the files
  # @return [Boolean]
  def self.installing?(dir)
    mark = File.join(dir, BUSY)
    File.exist?(mark) && Time.now - File.mtime(mark) < BUSY_FOR
  rescue SystemCallError
    false
  end

  # When the installer last finished here, or nil for a copy put in by hand.
  # @param dir [String] the folder holding the files
  # @return [Time, nil]
  def self.installed_at(dir)
    File.mtime(File.join(dir, '.install-manifest.json'))
  rescue SystemCallError
    nil
  end

  # The list as the load.rb in +dir+ has it now. An update may have replaced
  # the load.rb this module came from, and its ORDER names the old version's
  # files. The file is read inside a module of its own, so nothing here is
  # defined again.
  # @param dir [String] the folder holding the files
  # @return [Array<String>]
  def self.order_now(dir)
    path = File.join(dir, 'load.rb')
    fresh = Module.new
    fresh.module_eval(File.read(path), path, 1)
    fresh.const_get(:LodeFiles, false).const_get(:ORDER, false)
  end

  # +load+ rather than +require+, so a restart picks up changed files. An
  # update at login can land while they load: wait for one under way, and
  # load once more if one came in meanwhile, so the files of two versions
  # are never left loaded together. Each pass reads the list again, because
  # an update can add files and take files away. A pass that fails while an
  # update comes in (a file it took away, a file of the new version loaded
  # among the old) is the same case: the next pass loads the new version.
  # @param dir [String] the folder holding the files
  # @return [void]
  def self.load_all(dir = __dir__)
    2.times do |pass|
      waited = Time.now
      sleep 0.1 while installing?(dir) && Time.now - waited < BUSY_WAIT
      before = installed_at(dir)
      begin
        order_now(dir).each { |file| load File.join(dir, "#{file}.rb") }
      rescue StandardError, ScriptError
        raise unless pass.zero? && (installing?(dir) || installed_at(dir) != before)
      end
      break unless installing?(dir) || installed_at(dir) != before
    end
  end
end
