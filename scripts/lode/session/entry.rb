# Started from the launcher's Frontends entry; the saved settings' defaults.

module Lode
  # --- started from the launcher's LODE frontend --------------------------
  # The Frontends tab's LODE entry (data/frontends.yml) runs
  # data/lode/connector.rb, and Lich names the session
  # 'lode'. The suite, and other scripts, follow Saga's stream and
  # checks, so the session reports Saga: from here on, or when LODE was
  # started before the login, once that is done (session/early).
  FRONTEND_ENTRY = 'lode'

  # How the session was launched: the launcher passes --frontend=lode,
  # and the switch below leaves a mark on Lich's Frontend module for the
  # life of the Lich process, so a restarted suite still knows.
  def self.frontend_entry?
    $frontend.to_s == FRONTEND_ENTRY || ARGV.any? { |arg| arg.to_s.casecmp?("--frontend=#{FRONTEND_ENTRY}") } ||
      Lich::Common::Frontend.instance_variable_get(:@lode_entry) == true
  rescue StandardError
    false
  end

  # Whether the connector started this before the character was in.
  def self.early_start?
    Script.current.vars[1].to_s.casecmp?('early')
  rescue StandardError
    false
  end

  def self.report_saga
    return unless $frontend.to_s == FRONTEND_ENTRY && defined?(Lich::Common::Frontend)

    Lich::Common::Frontend.instance_variable_set(:@lode_entry, true)
    Lich::Common::Frontend.client = 'saga'
    Lich.log 'info: lode: launched as the LODE frontend; the session reports Saga'
  end
  report_saga unless early_start?

  # Emoji and symbols from their code points, made once each: the source
  # stays ASCII (the scripts repository refuses any other character).
  GLYPHS = {}
  U8 = ->(*cps) { GLYPHS[cps] ||= cps.pack('U*').freeze }

  # The ESP channels THOUGHTS can leave out, each a module of its own too:
  # the module's id => [the channel's word in the game's line, its name].
  ESP_CHANNELS = { 'esphelp' => %w[help Help], 'espgeneral' => %w[general General], 'espmerchant' => %w[merchant Merchant], 'espinvoker' => %w[invoker Invoker],
                   'espwyrmwatch' => %w[wyrmwatch Wyrmwatch], 'esponslaughts' => %w[onslaughts Onslaughts], 'esprealm' => %w[realm Realm] }.freeze
  ESP_KEYS = ESP_CHANNELS.to_h { |id, (word, _)| [id, "thoughts-#{word}"] }.freeze # THOUGHTS' switch for each

  DEFAULT_SETTINGS = {
    **ESP_KEYS.values.to_h { |key| [key, true] }, # the channel shows in THOUGHTS
    'display-silver'         => true,
    'display-bounty'         => true,
    'display-room'           => true,
    'display-favor'          => true,
    'display-atp'            => true,
    'display-tp'             => true,
    'display-fxp'            => true,
    'display-resources'      => true,
    'display-shadow-essence' => true,
    'display-percentcap'     => true,
    'display-bonuses'        => true,
    'display-loudxp'         => false,
    'display-debug'          => false,
    'silent-check-interval'  => 120,
    'scale'                  => 1.0,
    'on-top'                 => false,
    'auto-resize'            => true,
    'window-lock'            => false,
    'window-top'             => false,
    'window-width'           => 0,
    'window-height'          => 0,
    'design'                 => 'l6',
    'icons'                  => 'icons',
    'icon-color'             => 'full',
    'effect-icons'           => 36,
    'creature-icons'         => 24,
    'player-icons'           => 24,
    'gem-icons'              => 24,
    'doll'                   => 'auto',
    'doll-looks'             => true,
    'doll-hurt-only'         => false, # the eyes, BACK and NERVES only where there is a wound or a scar
    'doll-bleed'             => true, # a mark on each wound that bleeds or is bandaged (a quiet HEALTH while you bleed)
    'doll-click'             => 'auto', # DOLL_CLICKS: what a click on a wound does
    'palette'                => 'modern',
    'doll-file'              => '',
    'target-row'             => true,
    'creatures-head'         => true, # CREATURES' heading: its title, NAME / NOUN and the counts
    'players-head'           => true, # PLAYERS' heading: its title and how many
    'creature-pictures'      => true, # each creature's own picture in CREATURES, where it has one
    'creature-hp-current'    => false,
    'creature-hp-max'        => false,
    'creature-hp-percent'    => false,
    'creature-brief'         => false, # its counts and bounty only, while BATTLE shows
    'creature-show-count'    => true, # CREATURE_SHOWS
    'creature-show-hazards'  => true,
    'creature-show-dead'     => true,
    'creature-show-bounty'   => true,
    'bar-health'             => true, # BAR_SHOWS
    'bar-mana'               => true,
    'bar-stamina'            => true,
    'bar-spirit'             => true,
    'bar-stance'             => true,
    'bar-burden'             => true,
    'bar-mind'               => true,
    'bar-weekly'             => true,
    'bar-total'              => true,
    'bar-lum'                => true,
    'bar-fash'               => true,
    'bar-rpa'                => true,
    'bar-scroll'             => true,
    'battle-names'           => true,
    'battle-health'          => 'numbers', # BATTLE_HP_SHOWS
    'battle-dead'            => 'count', # BATTLE_DEADS
    'battle-hazards'         => false,
    'battle-loot'            => false, # what a search gave you over the creatures, its lines out of the story
    'battle-arrivals'        => false, # creatures coming and going left out of the story while BATTLE shows
    'battle-hazard-lines'    => false, # ... hazards forming and fading
    'battle-companion'       => false, # ... your companion following and idling
    'battle-flavor'          => false, # ... a creature's very same line after five times
    'battle-group'           => false,
    'battle-room'            => false, # everyone else in the room too
    'battle-group-hurt'      => true, # your group's injuries in words, and all their statuses
    'battle-group-align'     => 'center', # BATTLE_GROUP_ALIGNS
    'battle-bars'            => false,
    'battle-bars-size'       => 100, # percent, BATTLE_BARS_SIZE
    'battle-bars-place'      => 'bottom', # BATTLE_BARS_PLACES
    'battle-face'            => 'right', # BATTLE_FACES; with your doll there, they face it
    'battle-formation'       => 'dynamic', # BATTLE_FORMATIONS
    'battle-justify'         => 'center', # BATTLE_JUSTIFIES: where the dynamic formation stands
    'battle-fixed-size'      => 96, # pixels; these three: BATTLE_FIXED
    'battle-fixed-space'     => 100, # percent of the size between two of them; under 100 they overlap
    'battle-fixed-rows'      => 1,
    'battle-fixed-fit'       => true, # a creature as large as its row has room for, in place of the size
    'battle-doll'            => 'right', # BATTLE_DOLL_SIDES: the pictures face right, so nothing is made for it there
    'battle-doll-size'       => 100, # percent, BATTLE_DOLL_SIZE
    'battle-doll-debuffs'    => true, # your statuses and debuffs at its left
    'battle-doll-buffs'      => true, # your buffs at its right
    'battle-doll-hurt-only'  => true,
    'battle-doll-hits'       => true, # the damage you take, over it
    'battle-doll-fill'       => false, # as large as the part has room for, whatever its size
    'battle-doll-status'     => true, # your statuses in a row of their own over it
    'battle-doll-times'      => true, # the time left under each status, debuff and buff beside it
    'battle-doll-ring'       => true, # your roundtime as a ring under its feet
    'battle-doll-actions'    => '3', # ACT_LINES: how many of your last actions are listed under it
    'battle-map'             => false, # the map behind the creatures
    'battle-map-opacity'     => 30, # percent, BATTLE_MAP_OPACITY
    'battle-map-clicks'      => 'creatures', # BATTLE_MAP_CLICKS
    'battle-map-plates'      => true, # dark plates behind the words that stand on it
    'battle-bar-health'      => true, # BATTLE_BAR_SHOWS
    'battle-bar-mana'        => true,
    'battle-bar-stamina'     => true,
    'battle-bar-spirit'      => true,
    'battle-bar-stance'      => true,
    'battle-bar-burden'      => true,
    'battle-bar-mind'        => true,
    'battle-bar-lum'         => true, # the bonus chips, among the compact bars
    'battle-bar-fash'        => true,
    'battle-bar-rpa'         => true,
    'battle-bar-scroll'      => true,
    'battle-bar-rt'          => true, # the two roundtime bars among the compact ones
    'rt-style'               => 'dial',
    'rt-layout'              => 'auto',
    'rt-cast'                => true,
    'bigshot-restart'        => true,
    'bigshot-start'          => false,
    'item-drag'              => false,
    'inventory-hands'        => true, # INVENTORY: the RIGHT and LEFT rows at its top
    'hot-stance-1'           => 'offensive',
    'hot-stance-2'           => 'defensive',
    'hot-captions'           => true,
    'hot-title'              => true, # each bar's own title: HOTBAR, MAGIC, FAVORITES
    'hot-magic-title'        => true,
    'hot-fav-title'          => true,
    'hot-magic-captions'     => true,
    'hot-magic-times'        => false,
    'hot-fav-captions'       => true,
    'hot-fav-times'          => false,
    'hot-magic-hide-running' => false,
    'reconnect'              => false,
    'stay-open'              => false,
    'disarm-box'             => true,
    'alert-announce'         => false,
    'alert-announce-sound'   => 'default',
    'alert-whispers'         => false,
    'alert-whispers-sound'   => 'default',
    'alert-focused'          => false,
    'alert-focused-sound'    => 'default',
    'quick-disarms'          => false,
    'alert-ready'            => false,
    'alert-ready-sound'      => 'default',
    'alert-calendar'         => false,
    'alert-calendar-sound'   => 'default',
    'alert-apart'            => true, # only while GROUP over the map is on
    'alert-apart-sound'      => 'default',
    'cal-grouped'            => false,
    'cal-summary'            => true,
    'cal-warn-60'            => true,
    'cal-warn-45'            => true,
    'cal-warn-30'            => true,
    'cal-warn-15'            => true,
    'cal-warn-5'             => true,
    'settings-order'         => 'grouped',
    'hot-ready-flash'        => true,
    'item-log'               => true,
    'quick-gone'             => false,
    'quick-finditems'        => false,
    'combat-show'            => 'both',
    'combat-order'           => 'together',
    'combat-head'            => true,  # AS/CS/DS/TD: REFRESH and how old the reading is
    'combat-stance'          => true,  # AS/CS/DS/TD: the stance the numbers are for
    'combat-short'           => false, # AS/CS/DS/TD: shorthand names even where the long ones fit
    'combat-lines'           => false, # AS/CS/DS/TD: a line between each stat
    'timers-hide'            => '', # the kinds the Timers part leaves out, by TIMER_SECTIONS' names
    'creatures-fill'         => 'across', # each part's fill order (FILL_PARTS): across, down, or auto (timers)
    'players-fill'           => 'across',
    'timers-fill'            => 'auto',
    'buffs-fill'             => 'across',
    'debuffs-fill'           => 'across',
    'hotbar-fill'            => 'across',
    'hotmagic-fill'          => 'across',
    'hotfav-fill'            => 'across',
    'hotmagic2-fill'         => 'across',
    'hotmagic3-fill'         => 'across',
    'creatures-bottom'       => false, # BOTTOM_PARTS: start at the part's bottom and fill upward
    'players-bottom'         => false,
    'buffs-bottom'           => false,
    'debuffs-bottom'         => false,
    'creature-names'         => 'full',
    'treasure-names'         => 'full',
    'part-titles'            => true,
    'part-dividers'          => true,
    'part-outlines'          => false,
    'font-scale'             => 1.0,
    'onslaught'              => true,
    'messaging'              => true,
    'familiar-speech'        => true,
    'story-split'            => true,
    'story-native'           => true,
    'feed-pictures'          => true,
    'story-times'            => false,
    'death-lines'            => true, # NOUN DIES for each death the spam filter takes out of the story
    'story-hazards'          => 'auto',
    'story-hazard-names'     => true,
    'story-hazard-size'      => 180,
    'story-hazard-strength'  => 50,
    'story-prompt'           => false,
    'map-command'            => true,
    'map-track'              => 'off', # TRACK_MODES: one switch for all your characters on this computer
    'regional-maps'          => true, # on their rooms, once they are downloaded
    # Read aloud (1.47.0): new game text to your screen reader, the computer's voice or both.
    'reader'                 => false,
    'reader-to'              => 'auto',
    'reader-story'           => true,
    'reader-others'          => false,
    'reader-moves'           => 'friends',
    'reader-lich'            => false,
    'reader-friend-list'     => nil,
    'reader-speech'          => true,
    'reader-thoughts'        => true,
    'reader-announcements'   => true,
    'reader-windows'         => false,
    'reader-voice'           => '',
    'reader-rate'            => 0,
    'reader-volume'          => 100,
    # The L6 story (the setup window's Story and Text presets tabs).
    'links'                  => true,
    'link-colors'            => false,
    'link-underline'         => false,
    'room-brackets'          => true,
    'mono-presets'           => true,
    'bold-over-highlights'   => false,
    'toasts'                 => true,
    'triggers-on'            => true,
    'trigger-help'           => true,
    'triggers'               => '',
    # Macros (the setup window's Macros tab); nil is Saga's default set.
    'macros-on'              => true,
    'macros-numlock'         => false,
    'tab-target'             => true,
    'access-key'             => 'Alt+K', # the keyboard cursor's
    'simple-page'            => false,
    'simple-open'            => nil, # its open parts, once you open or close one
    'script-lich'            => false,
    'macro-set'              => 'Default',
    'macros'                 => nil,
    'background'             => '#1b212d',
    'window'                 => nil
  }.freeze

  DISPLAY_HELP = {
    'display-silver'         => 'Silver today (needs ;bank or ;ledger)',
    'display-bounty'         => 'Bounty points (needs ;bank or ;hud_bounty)',
    'display-room'           => 'Lich room number',
    'display-favor'          => 'Order of Voln favor',
    'display-atp'            => 'Experience until next ATP bar',
    'display-tp'             => 'Experience until next TP bar',
    'display-fxp'            => 'Field experience in the mind bar',
    'display-resources'      => 'Profession resource bars',
    'display-shadow-essence' => 'Shadow essence among your buffs (sorcerers)',
    'display-percentcap'     => 'Percent capped bar',
    'display-bonuses'        => 'Lumnis, Fash\'lo\'nae, RPA and 50% scroll chips',
    'display-loudxp'         => 'Echo each experience pulse',
    'display-debug'          => 'Debug messages'
  }.freeze

  # Body area => [CURE name, x, y] in window pixels. The figure faces you, so
  # its right side is on your left. Back and nerves sit beside the figure.
  BODY = {
    'head'      => ['head',       45, 17],
    'neck'      => ['neck',       45, 29],
    'rightEye'  => ['right eye',  17, 19],
    'leftEye'   => ['left eye',   73, 19],
    'chest'     => ['chest',      45, 42],
    'abdomen'   => ['abdomen',    45, 60],
    'rightArm'  => ['right arm',  27, 52],
    'leftArm'   => ['left arm',   63, 52],
    'rightHand' => ['right hand', 22, 84],
    'leftHand'  => ['left hand',  68, 84],
    'rightLeg'  => ['right leg',  37, 98],
    'leftLeg'   => ['left leg',   53, 98],
    'rightFoot' => ['right foot', 33, 123],
    'leftFoot'  => ['left foot',  57, 123],
    'back'      => ['back', 9, 108],
    'nsys'      => ['nerves', 81, 108]
  }.freeze

  # The custom doll (scripts/customuberbarwebuidoll.png). Image pixels: its
  # size, the box the figure fills inside the transparent margin, and where
  # each body part is. It is drawn DOLL_HEIGHT tall from (DOLL_LEFT, DOLL_TOP).
  DOLL_FILE = 'customuberbarwebuidoll.png'.freeze
  DOLL_SIZE = [1060, 1484].freeze
  DOLL_BOX = [183, 9, 856, 1464].freeze # x1, y1, x2, y2
  DOLL_LEFT = 8
  DOLL_AREA_W = 94 # the doll part's natural width: each doll is centred in it
  DOLL_TOP = 4
  DOLL_HEIGHT = 164
  DOLL_POINTS = {
    'head'      => [530, 50],
    'neck'      => [530, 225],
    'chest'     => [522, 360],
    'abdomen'   => [525, 455],
    'rightArm'  => [368, 450],
    'leftArm'   => [692, 450],
    'rightHand' => [300, 715],
    'leftHand'  => [752, 715],
    'rightLeg'  => [478, 880],
    'leftLeg'   => [584, 880],
    'rightFoot' => [466, 1415],
    'leftFoot'  => [596, 1415]
  }.freeze

  # The lich dolls (pictures/dolls) share the custom doll's canvas
  # and box, and one frame between them, so robed and outline put every
  # badge in the same place.
  LICH_DOLL_POINTS = {
    'head' => [521, 204], 'neck' => [521, 337], 'chest' => [521, 470], 'abdomen' => [521, 659],
    'rightArm' => [375, 516], 'leftArm' => [667, 516], 'rightHand' => [333, 782], 'leftHand' => [719, 782],
    'rightLeg' => [427, 951], 'leftLeg' => [615, 951], 'rightFoot' => [424, 1406], 'leftFoot' => [619, 1406]
  }.freeze
end
