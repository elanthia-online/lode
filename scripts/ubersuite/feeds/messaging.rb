# Messaging markers.

# @@RUNTIME@@ (the offline screenshot harness loads only the code above)

# --- emessaging_sagapanel's logic, built in --------------------------------
# Copied from emessaging_sagapanel.lic v1.0 (Tysong's messaging.lic): the
# region markers on death messages, On / Off on arrivals and departures, the
# channel icons in thoughts, the announcement marker, and your familiar's
# speech copied into Speech. Its hook changes the game's lines before the
# story sees them, as the panel did. --messaging=off leaves the lines alone.
module UberSuiteMessaging
  extend self

  @familiar_cache = { mtime: nil, re: nil }

  DEATH_MARKER_UTF8 = [0x1FAA6].pack("U*")
  DEATH_MARKER_XML = "&#x1FAA6;"
  DEATH_MARKER_ASCII = "[RIP]"
  DEATH_MARKER = DEATH_MARKER_UTF8

  # Inserted before the first visible text in each Announcements stream.
  ANNOUNCEMENT_MARKER_UTF8 = [0x1F4E2].pack("U*")
  ANNOUNCEMENT_MARKER_XML = "&#x1F4E2;"
  ANNOUNCEMENT_MARKER_ASCII = "[Announcement]"

  # Channel-name icons: replaces "[Merchant]" etc with an icon in the
  # transformed text. Same dual-representation approach as DEATH_MARKER --
  # messaging_transform inserts the UTF8 form, and messaging_frontend_text
  # below converts it to the XML numeric-character-reference form on Saga
  # specifically, where raw UTF8 embedded in dialog-control content doesn't
  # render reliably. Every other frontend gets a plain ASCII fallback.

  CHANNEL_ICONS_UTF8 = {
    'Merchant'   => [0x1F4B0].pack("U*"),
    'General'    => [0x1F4DC].pack("U*"),
    'Help'       => [0x2753].pack("U*"),
    'Wyrmwatch'  => [0x1F432].pack("U*"),
    'Onslaughts' => [0x1F6F8].pack("U*"),
    'Realm'      => [0x1F3F0].pack("U*"),
    'Invoker'    => [0x1F9D9, 0x200D, 0x2640, 0xFE0F].pack("U*")
  }.freeze

  CHANNEL_ICONS_XML = {
    'Merchant'   => "&#x1F4B0;",
    'General'    => "&#x1F4DC;",
    'Help'       => "&#x2753;",
    'Wyrmwatch'  => "&#x1F432;",
    'Onslaughts' => "&#x1F6F8;",
    'Realm'      => "&#x1F3F0;",
    'Invoker'    => "&#x1F9D9;&#x200D;&#x2640;&#xFE0F;"
  }.freeze

  # Cached once at script start rather than re-checked on every call --
  # querying it fresh per line risked an inconsistent answer within the same
  # session (some messages getting the safe XML-entity form, others getting
  # raw UTF8 bytes that can arrive mojibake'd depending on how they're
  # ultimately relayed).
  MESSAGING_SAGA_FRONTEND = ($frontend == 'saga')

  # messaging_transform always inserts the raw UTF8 marker/icon forms; this
  # converts them to whatever's actually safe for the connected frontend.
  # Emoji substitution is Saga-only (via the XML numeric-character-reference
  # form). Every other frontend -- Wrayth, GSL (Wizard/Avalon), etc. -- gets
  # a plain ASCII fallback instead: neither Lich's own transport nor the
  # server itself reliably supports non-ASCII for those clients (per horibu),
  # so raw UTF8 is never sent to them. The death marker becomes "[RIP]", and
  # channel icons revert to the plain "[Channel]" tag the game itself sent.
  def messaging_frontend_text(text)
    result = text.to_s
    if MESSAGING_SAGA_FRONTEND
      result = result.gsub(DEATH_MARKER_UTF8, DEATH_MARKER_XML)
      result = result.gsub(ANNOUNCEMENT_MARKER_UTF8, ANNOUNCEMENT_MARKER_XML)
      CHANNEL_ICONS_UTF8.each { |channel, utf8| result = result.gsub(utf8, CHANNEL_ICONS_XML[channel]) }
    else
      result = result.gsub(DEATH_MARKER_UTF8, DEATH_MARKER_ASCII)
      result = result.gsub(ANNOUNCEMENT_MARKER_UTF8, ANNOUNCEMENT_MARKER_ASCII)
      CHANNEL_ICONS_UTF8.each { |channel, utf8| result = result.gsub(utf8, "[#{channel}]") }
    end
    result
  end

  def messaging_mark_announcement(text, streams)
    return text if streams.empty? && !text.include?('announcements')

    # The stream opener and the announcement text can arrive in separate chunks.
    # Leave the routing and formatting tags intact until visible text arrives.
    text.gsub(/<(?:[^<>"']|"[^"]*"|'[^']*')*>|[^<]+/) do |part|
      case part
      when /\A<pushStream\b[^>]*\s+id=['"]([^'"]+)['"]/
        announcement = Regexp.last_match(1) == 'announcements'
        streams << announcement if announcement || !streams.empty?
      when /\A<popStream\b/
        streams.pop
      when /\A<prompt\b/
        streams.clear
      when /\A\s*[^<\s]/
        if streams.last
          streams[-1] = false
          part = part.sub(/\A\s*/) { |indent| "#{indent}#{ANNOUNCEMENT_MARKER_UTF8} " }
        end
      end
      part
    end
  end

  def messaging_transform(server_string, announcement_streams = [])
    server_string = " #{server_string}" if server_string =~ /\A\*\s/
    # Every pattern below needs a '*' followed by whitespace; skipping the
    # chain without one leaves the result the same and saves about 100
    # regex scans per game line.
    result = if !server_string.match?(/\*\s/)
               server_string
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) just bit the dust\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Wehnimer's Landing #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just bit the dust\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Wehnimer's Landing #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) just got squashed\!\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Cysaegir #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just got squashed\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Cysaegir #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) has gone to feed the fishes\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} River's Rest #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has gone to feed the fishes\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} River's Rest #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) just turned (?:.*) last page\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Ta'Illistim #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just turned (?:.*) last page\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Ta'Illistim #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) was just put on ice\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Icemule Trace #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) was just put on ice\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Icemule Trace #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) just punched a one-way ticket\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Teras Isle #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just punched a one-way ticket\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Teras Isle #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) is going home on (?:.*) shield\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Ta'Vaalor #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is going home on (?:.*) shield\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Ta'Vaalor #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) just took a long walk off of a short pier\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Solhaven #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just took a long walk off of a short pier\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Solhaven #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) is dust in the wind\!(.*)$/
               "#{$1}#{$2} #{DEATH_MARKER} Four Winds Isle #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is dust in the wind\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Four Winds Isle #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) is six hundred feet under\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Zul Logoth #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is six hundred feet under\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Zul Logoth #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just lost (?:.*) way somewhere in the Settlement of Reim\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Reim #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just perished defending a fortress within Reim\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Reim #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just gave up the ghost\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Trail to Icemule or Solhaven #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) may just be going home on (?:.*) shield\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Red Forest/Aradhul Road #{$3}\n"
             elsif server_string =~ /(.*) \* The death cry of (.*) echoes in your mind\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Rift #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) flame just burnt out in the Sea of Fire\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Sanctum of Scales #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is off to a rough start\!  (?:.*) life on land appears to be as rough as (?:.*) life at sea\.(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Kraken's Fall #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) life on land appears to be as rough as (?:.*) life at sea\.(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Kraken's Fall #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just sank to the bottom of the Tenebrous Cauldron\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Open Sea Adventures #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just (?:.*) the Elemental Confluence\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Elemental Confluence #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is going home from the Elemental Confluence on (?:.*) shield\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Elemental Confluence #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is dust in the winds of the Elemental Confluence\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Elemental Confluence #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has gone to feed the fishes in the Elemental Confluence\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Elemental Confluence #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) failed to bring a shrubbery to the Night at the Academy\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Night at the Academy #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) failed within the Bank at Bloodriven\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Duskruin Heist #{$3}\n"
             elsif server_string =~ /(.*?)\s*\*\s+(.*) was just defeated during round (\d+) in Endless Swarm Duskruin Arena\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Round #{$3} Swarm #{$4}\n"
             elsif server_string =~ /(.*?)\s*\*\s+(.*) was just defeated during round (\d+) in Endless Duskruin Arena\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Round #{$3} Endless #{$4}\n"
             elsif server_string =~ /(.*?)\s*\*\s+(.*) was just defeated during round (\d+) in Duskruin Arena\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Round #{$3} Arena #{$4}\n"
             elsif server_string =~ /(.*) \* (.*) was just defeated in Duskruin Arena\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Duskruin Arena #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) hopes just sank in Sailor\'s Grief\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Sailor's Grief #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just got iced in the Hinterwilds\!(.*)/
               "#{$1}#{$2} #{DEATH_MARKER} Hinterwilds #{$3}\n"
=begin
BEGIN LOGIN/LOGOUT MESSAGING
=end
             elsif server_string =~ /(.*) \* (.*) joins the adventure\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) rises from (?:.*) grave!  There was much rejoicing\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) takes off (?:.*) lobster bib and gets ready for action\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Looks like (.*) is awake.  Good morning, Elanthia\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A warhorn's clarion call rings out, heralding the return of (.*)\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A cloud of deep shadow coalesces, then fades to reveal (.*)\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Pour some coffee, (.*) has arrived\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A snowy white owl grasping a silver dagger soars in, heralding the sudden arrival of (.*)\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A trio of blaring horns broadcasts (.*) arrival\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Got jasmine\?  (.*) does\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* The reverberating sound of a gong announces the arrival of (.*)\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has arrived, munching the last bite of a big pickle\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has arrived to save the day\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) arrives, in search of mines and tunnels\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) arranges (?:.*) quills and parchments, ready to begin\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) arrives, proudly displaying (?:.*) papers\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A chorus of squawking penguins signals the arrival of (.*)\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) hops off the turnip wagon, ready to defend the town\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) hits the cobblestones running\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Rejoice, peasants! (.*) has arrived and the adventure can truly begin\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) returns for more merrymaking\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has decided to drop anchor in this fine port of call\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A troop of minstrels sings, their voices in perfect harmony, crooning the arrival of (.*)\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has come out of a rabbit hole, and is ready for adventure\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Hey, what's that smell? Oh, it's (.*)\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* A deep-voiced announcer loudly proclaims, "Heeeere's (.*)\!"(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) arrives, accompanied by a fanfare of trumpets\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* Roaring applause accompanies the arrival of (.*)\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* The POP of a cork accompanies the arrival of (.*)\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just sneaked back in\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has arrived, as gorgeous as ever\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) returns from the wild\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* The level of empathy and common decency ceases to exist upon (.*)'s arrival\.(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has arrived to replenish (?:.*) stockpile of reagents\!(.*)/
               "#{$1}#{$2} On #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) returns home from a hard day of adventuring\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has disconnected\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) just got knocked over the head and dragged down a dark alley.  Good night, (?:.*)\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* Encroaching dark shadows swallow (.*) and then dissolves, leaving nothing behind\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* The ground trembles briefly as (.*) heads off\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) grabs a crystal amulet and heads off, looking for a boot\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) puts away (?:.*) shovel and heads for the nearest tavern\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) returns home, closing t(?:.*) chapter of (?:.*) book\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) calls a halt to (?:.*) campaign for the day\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) packs up (?:.*) tarts and heads home\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) retires before losing any more deeds\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) hits the road\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* With a heavy heart, (.*) trudges away. Life will simply not be the same without him\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) shall return to the merriment, anon\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is out like a trout\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* With skill and remarkable flair, (.*) delivers a memorable farewell serenade as he wanders off\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) is late for a very important date and jumps back down a rabbit hole\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) departs, vowing to fight another day\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has gone home. Someone spray the disinfectant\!(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* A deep-voiced announcer loudly declares, "(.*) has left the realms\!"(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* Worn out from (?:.*) heroic adventures, (.*) shuffles out of Elanthia\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* A sad trombone refrain bids farewell to (.*)\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* The faint sound of weeping signifies (.*)'s departure\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* With skill and remarkable flair, (.*) delivers a memorable farewell serenade as (?:.*) wanders off\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) goes home to sleep it off\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* Pounding hoofbeats build, and (.*) appears to ride off on a snowy white horse\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* The jasmine supply has been gravely diminished, so (.*) is going home\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) has had enough of t(?:.*) for the time being\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) goes off to primp and preen\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \*  Gathering the folds of (?:.*), (.*) tiredly climbs a nearby tree for a nap\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) leaves to heed the call of nature\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             elsif server_string =~ /(.*) \* (.*) returns to the workshop\.(.*)/
               "#{$1}#{$2} Off #{$3}\n"
             else
               server_string
             end

    # Plain-text swaps, only when a tag could be present (no regex built per line).
    if result&.include?('[')
      CHANNEL_ICONS_UTF8.each { |channel, icon| result = result.gsub("[#{channel}]", icon) }
    end

    messaging_mark_announcement(result, announcement_streams)
  end

  DEATH_STREAM_GSL_OPEN  = "\034GSw00003\r\n"
  DEATH_STREAM_GSL_CLOSE = "\034GSw00004\r\n"

  MESSAGING_GSL_FRONTEND = defined?(Frontend) && Frontend.respond_to?(:supports_gsl?) && Frontend.supports_gsl? ? true : false

  MESSAGING_SENTINEL_FRONTEND = defined?(Frontend) && Frontend.respond_to?(:supports_sentinel?) && Frontend.supports_sentinel? ? true : false

  # Real downstream game text always gets run through Game.process_downstream_
  # hooks, which -- on frontends that support it (Saga) -- prefixes every
  # line with Frontend::ORIGIN_SENTINEL (a leading \x1f) before it reaches
  # the client. That's how Saga knows a line is Lich-touched and should get
  # its dimmed "line-lich" treatment, and critically it's also what tells
  # Saga's parser "this Lich-marked stretch is now over" so it stops dimming
  # unrelated lines that come after.
  #
  # _respond() bypasses that whole pipeline -- it writes straight to the
  # client, so nothing we _respond() ever gets the sentinel automatically.
  # Once *anything* elsewhere trips Saga's dimming state (which ordinary
  # gameplay does constantly), our un-prefixed _respond() output reads as
  # "not part of that Lich-marked stretch" and can get pulled into the wrong
  # font/opacity, or leave the dimming stuck on for whatever comes next.
  # Applying the same sentinel ourselves, the same way core does, keeps our
  # output consistent with however the rest of the stream is currently
  # classified instead of fighting it.
  def messaging_apply_sentinel(text)
    return text unless MESSAGING_SENTINEL_FRONTEND && defined?(Game) && Game.respond_to?(:prefix_origin_sentinel)

    Game.prefix_origin_sentinel(text)
  end

  # Wraps text in the same stream tags the game itself uses for the Deaths
  # and Arrivals panel, so sending it through _respond lands it in that
  # panel specifically instead of the main story window. XML frontends
  # (Saga/Wrayth) get the real <pushStream id="death"/>...<popStream/> pair;
  # Wizard/Avalon get the raw GSw00003/GSw00004 markers Lich's own GSL
  # conversion (lib/global_defs.rb) produces for this same stream. text is
  # chomped first -- every messaging_transform branch already ends its
  # output with "\n", and leaving that in place before adding our own
  # trailing line ending doubled up into an extra blank line/gap in the
  # panel between entries.
  def messaging_death_window(text)
    text = text.to_s.chomp
    if MESSAGING_GSL_FRONTEND
      "#{DEATH_STREAM_GSL_OPEN}#{text}\r\n#{DEATH_STREAM_GSL_CLOSE}"
    else
      "<pushStream id=\"death\"/>#{text}<popStream/>\r\n"
    end
  end

  # Wraps text in the same stream tags the game itself uses for the Thoughts
  # panel (where official channel messages -- Merchant, General, etc. --
  # normally land), so *esptest can confirm the channel icons render there.
  # XML frontends get the real <pushStream id="thoughts"/>...<popStream/>
  # pair; GSL frontends have no simple marker pair for this stream (see
  # lib/messaging.rb's stream_window), so it's phrased the same way Lich's
  # own core ESP helper already does for GSL clients.
  def messaging_thoughts_window(text)
    text = text.to_s.chomp
    if MESSAGING_GSL_FRONTEND
      "You hear the faint thoughts of LICH-MESSAGE echo in your mind:\r\n#{text}\r\n"
    else
      "<pushStream id=\"thoughts\"/>#{text}<popStream/>\r\n"
    end
  end

  def messaging_self_test
    tests = {
      "Wehnimer's Landing"           => '* Testperson just bit the dust!',
      'Cysaegir'                     => '* Testperson just got squashed!',
      "River's Rest"                 => '* Testperson has gone to feed the fishes!',
      "Ta'Illistim"                  => '* Testperson just turned her last page!',
      'Icemule Trace'                => '* Testperson was just put on ice!',
      'Teras Isle'                   => '* Testperson just punched a one-way ticket!',
      "Ta'Vaalor"                    => '* Testperson is going home on her shield!',
      'Solhaven'                     => '* Testperson just took a long walk off of a short pier!',
      'Four Winds Isle'              => '* Testperson is dust in the wind!',
      'Zul Logoth'                   => '* Testperson is six hundred feet under!',
      'Reim'                         => '* Testperson just lost her way somewhere in the Settlement of Reim!',
      'Trail to Icemule or Solhaven' => '* Testperson just gave up the ghost!',
      'Red Forest/Aradhul Road'      => '* Testperson may just be going home on her shield!',
      'Rift'                         => '* The death cry of Testperson echoes in your mind!',
      'Sanctum of Scales'            => '* Testperson flame just burnt out in the Sea of Fire!',
      "Kraken's Fall"                => "* Testperson life on land appears to be as rough as her life at sea.",
      'Open Sea Adventures'          => '* Testperson just sank to the bottom of the Tenebrous Cauldron!',
      'Elemental Confluence'         => '* Testperson is dust in the winds of the Elemental Confluence!',
      'Night at the Academy'         => '* Testperson failed to bring a shrubbery to the Night at the Academy!',
      'Duskruin Heist'               => '* Testperson failed within the Bank at Bloodriven!',
      'Round 25 Arena'               => '* Testperson was just defeated during round 25 in Duskruin Arena!',
      'Round 42 Endless'             => '* Testperson was just defeated during round 42 in Endless Duskruin Arena!',
      'Round 32 Swarm'               => '* Testperson was just defeated during round 32 in Endless Swarm Duskruin Arena!',
      'Duskruin Arena'               => '* Testperson was just defeated in Duskruin Arena!',
      "Sailor's Grief"               => "* Testperson's hopes just sank in Sailor's Grief!",
      'Hinterwilds'                  => '* Testperson just got iced in the Hinterwilds!'
    }

    area, input = tests.to_a.sample
    actual = messaging_transform(input).to_s.strip
    frontend_actual = messaging_frontend_text(actual)

    respond ''
    respond "#{DEATH_MARKER} Messaging random death test: #{area}"
    respond "  input:  #{input}"
    respond "  output: #{actual}"
    if actual == input
      respond '  FAIL: message was not transformed.'
    elsif actual.include?(DEATH_MARKER)
      respond "  PASS: #{DEATH_MARKER} death marker displayed and message transformed."
    else
      respond '  FAIL: message transformed without death marker.'
    end
    respond ''

    _respond(messaging_apply_sentinel(messaging_death_window(frontend_actual))) unless frontend_actual.empty?
  end

  # Runs every channel through messaging_transform at once and pushes the
  # results into the Thoughts panel as a single block, so all seven icons
  # can be visually checked in one shot instead of relying on random sampling
  # the way the death test does.
  def messaging_esp_test
    respond ''
    respond "Messaging ESP/channel icon test (#{CHANNEL_ICONS_UTF8.size} channels):"

    panel_lines = []
    CHANNEL_ICONS_UTF8.each do |channel, icon|
      input = "[#{channel}]-Testperson: \"This is a test message.\""
      actual = messaging_transform(input).to_s
      passed = actual.include?(icon) && !actual.include?("[#{channel}]")

      respond "  #{channel.ljust(10)} input:  #{input}"
      respond "  #{' ' * 10} output: #{actual}"
      respond "  #{' ' * 10} #{passed ? 'PASS' : 'FAIL: channel tag was not replaced.'}"

      panel_lines << messaging_frontend_text(actual)
    end
    respond ''

    combined = panel_lines.join("\r\n")
    _respond(messaging_apply_sentinel(messaging_thoughts_window(combined))) unless combined.empty?
  end

  def messaging_announcement_test
    samples = {
      'inline'              => ["<pushStream id='announcements'/>This is a test announcement.<popStream/>"],
      'split across chunks' => ["<pushStream id='announcements'/>\r\n",
                                "<pushBold/>This is a test announcement.<popBold/>\r\n",
                                "<popStream id='announcements'/>"]
    }

    samples.each do |label, chunks|
      streams = []
      actual = chunks.map { |chunk| messaging_transform(chunk, streams) }.join
      if actual.scan(ANNOUNCEMENT_MARKER_UTF8).size == 1 && actual.include?("#{ANNOUNCEMENT_MARKER_UTF8} This is")
        respond "Messaging announcement test (#{label}): PASS"
        _respond(messaging_apply_sentinel(messaging_frontend_text(actual)))
      else
        respond "Messaging announcement test (#{label}): FAIL"
      end
    end
  end

  # The familiars whose speech is copied: this character's own, as
  # familiar_voice recorded it (data/<game>-<name>/familiar_voice.json), plus
  # the two older defaults. Reread whenever that file changes, so a new
  # familiar is followed without restarting.
  MESSAGING_FAMILIAR_DEFAULTS = ['fat white cat', 'little blue penguin'].freeze
  @familiar_cache = { mtime: nil, re: nil }

  def messaging_familiar_re
    # The file is checked at most every 2 seconds, not on every game line.
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    checked = @familiar_cache[:checked]
    return @familiar_cache[:re] if @familiar_cache[:re] && checked && now - checked < 2

    @familiar_cache[:checked] = now
    ident = "#{XMLData.game}-#{Char.name}".gsub(/[^A-Za-z0-9_-]/, '_')
    path = File.join($data_dir.to_s, ident, 'familiar_voice.json')
    mtime = (File.mtime(path) rescue nil)
    cache = @familiar_cache
    return cache[:re] if cache[:re] && cache[:mtime] == mtime
    names = MESSAGING_FAMILIAR_DEFAULTS.dup
    if mtime
      desc = (JSON.parse(File.read(path))['familiar'].to_s.strip rescue '')
      names.unshift(desc) unless desc.empty?
    end
    cache[:mtime] = mtime
    cache[:re] = /\A\s*(<preset id=['"]speech['"]><pushBold\/>(?:An?|The) <a\b[^>]*>(?:#{names.uniq.map { |n| Regexp.escape(n) }.join('|')})<\/a><popBold\/> [a-z]+s,<\/preset> "[^\r\n]*")\s*\z/i
  end

  # Track stream tags across hook calls to exclude remote familiar views and
  # existing Speech copies. The caller retains the original game output.
  def messaging_familiar_speech(text, streams)
    speech_re = messaging_familiar_re
    copies = []
    text.each_line do |line|
      local = streams.empty?
      # Prompts end a server response; inventory refreshes in live logs can
      # leave their stream open without an explicit popStream.
      line.scan(/<pushStream\b[^>]*\bid=['"]([^'"]+)['"][^>]*>|(<(?:popStream|prompt)\b[^>]*>)/) do |id, pop|
        pop ? streams.clear : streams.replace([id])
      end
      next unless local && line !~ /<(?:pushStream|popStream)\b/

      match = line.match(speech_re)
      copies << "<pushStream id=\"speech\"/>#{match[1]}<popStream/>\r\n" if match
    end
    copies
  end

  HOOK = 'ubersuite_webui_messaging'.freeze
  COMMAND = /\A\*messaging\s+(anntest|esptest|help|test)\z/i.freeze

  # The panel's hook: familiar speech copied to Speech, then the markers.
  def start(mark_messages: true, familiar_speech: true)
    familiar_streams = []
    announcement_streams = []
    DownstreamHook.remove(HOOK) rescue nil
    copy_familiar = familiar_speech && MESSAGING_SAGA_FRONTEND
    return unless mark_messages || copy_familiar

    DownstreamHook.add(HOOK, proc do |server_string|
      begin
        if copy_familiar
          messaging_familiar_speech(server_string, familiar_streams).each do |copy|
            _respond(messaging_apply_sentinel(copy))
          end
        end
        mark_messages ? messaging_frontend_text(messaging_transform(server_string, announcement_streams)) : server_string
      rescue StandardError
        server_string
      end
    end, persist: false)
  end

  def stop
    DownstreamHook.remove(HOOK) rescue nil
  end

  # *messaging help / test / esptest / anntest, as the panel answers them.
  def command(text)
    case text[COMMAND, 1].to_s.downcase
    when 'test' then messaging_self_test
    when 'esptest' then messaging_esp_test
    when 'anntest' then messaging_announcement_test
    when 'help'
      respond ""
      respond ""
      respond ""
      respond "    Abbreviations:"
      respond "       WL    - Wehnimer's Landing"
      respond "       CY    - Cysaegir"
      respond "       RR    - River's Rest"
      respond "       TI    - Ta'Illistim"
      respond "       IMT   - Icemule Trace"
      respond "       KD    - Kharam Dzu (Teras Isle)"
      respond "       TV    - Ta'Vaalor"
      respond "       SOL   - Solhaven"
      respond "       FWI   - Four Winds Isle"
      respond "       ZUL   - Zul Logoth"
      respond "       REIM  - Settlement of REIM"
      respond "       TRAIL - Trail to Solhaven/Icemule, Castle Varunar"
      respond "       RED   - Red Forest & Aradhul Road"
      respond "       RIFT  - Pinerfar/Rift"
      respond "       SOS   - Sanctum of Scales"
      respond "       EC    - Elemental Confluence"
      respond "       KF    - Kraken's Fall"
      respond "       OSA   - Open Sea Adventures"
      respond "       HW    - Hinterwilds"
      respond ""
    end
  end
end
