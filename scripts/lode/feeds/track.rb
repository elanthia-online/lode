# Your own characters on the map (TRACK), and keeping a group of them together (GROUP).
require 'fileutils'
require 'json'

module Lode
  # Each LODE leaves the room its character is in, and whom it follows, in a
  # small file on this computer; the others read it. Nothing goes out of it.
  #
  # A group is known by what its followers remember: each one's file names its
  # leader. That memory outlasts Lich's own list, which the separation itself
  # empties. A follower alone decides that it was left behind, goes back and
  # joins again; every other LODE only shows what its file says. The leader's
  # opens the group to it (GROUP OPEN), and is otherwise left alone: it gets the
  # warning and the alarm.
  TRACK_MODES = { 'off' => 'Not shown', 'track' => 'Show them on the map (TRACK)', 'group' => 'Show them, and keep my group together (GROUP)' }.freeze
  TRACK_EVERY = 0.5 # seconds between two looks
  TRACK_STILL = 4 # told again after this long with no change, so it is known to be fresh
  TRACK_STALE = 15 # not believed when it is older
  TRACK_GONE = 30 # a leader not heard of for this long has logged off: the group is forgotten
  TRACK_APART = 3 # seconds in two rooms before it counts: walking together is never this far behind
  TRACK_TRAIL = 2 # seconds of my own last rooms: a leader's file can still name one of them while we walk
  TRACK_SETTLE = 2 # after a group ended on purpose, before Lich's list is believed again
  TRACK_IDLE = 30 # seconds both stand still in town before the one who followed goes back: a sale takes less
  TRACK_NEAR = 20 # by the map, where a plain step is 0.2, the most it goes by itself after a parting in town:
  # the longest way across a town is 17 (84 rooms), the shortest to another town 28 (142 rooms)
  TRACK_TOWN_STEPS = 6
  TRACK_TOWN_TAGS = ['town', 'bank', 'gemshop', 'furrier', 'locksmith', 'inn', 'advguild', 'npccleric', 'npchealer', 'herbalist', 'pawnshop',
                     'weaponshop', 'armorshop', 'post office', 'locksmith pool', 'locksmithpool', 'urchin-access', 'publiclockers', 'meta:locker'].freeze
  TRACK_UID = (1..4_294_967_295).freeze # Lich puts a far larger number where the game gives a room none
  TRACK_ROOM = (1..9_999_999).freeze
  TRACK_NAME = /\A[A-Z][A-Za-z]{1,29}\z/.freeze
  TRACK_ICONS = { 'IconDEAD' => 'dead', 'IconSTUNNED' => 'stunned', 'IconWEBBED' => 'webbed' }.freeze
  # What a follower says of its way back; %s is its leader.
  TRACK_WHY = { 'walking' => 'on the way back to %s', 'dead' => 'dead', 'stunned' => 'stunned', 'webbed' => 'webbed', 'hidden' => 'cannot see %s there',
                'closed' => 'could not join: is the group of %s open?', 'unmapped' => 'the map does not know the room of %s', 'noway' => 'found no way to %s',
                'far' => 'too far to walk by itself' }.freeze
  # Left running while a follower walks back: they heal it, or keep watch.
  TRACK_KEEP = %w[ecure ecleanse eherbs useherbs healself reserve scriptcheckwatch go2].freeze
  # In town one of these is an errand: nobody is called away from it.
  TRACK_ERRANDS = %w[go2 eloot ebounty sellgem foreach tpick ebox disarmed alchemy blackarts ewaggle waggle dirty-deeds bigshot hunt3_v2].freeze
  TRACK_RECALL = 120 # seconds after LODE ended that one who was apart still goes back, when it starts again
  # For this walk alone: nothing that costs silver or takes another way than the legs.
  # (go2 passes over an 'off' for the last two, so they are put off around the walk)
  TRACK_GO2 = %w[--disable-confirm --preserve-scripts --max-stuck=60 --get-silvers=off --use-portmasters=off --use-urchins=off --use-seeking=off --fwi-trinket=off --use-gigas-hwtravel=off --stop-for-dead=off].freeze
  TRACK_WAYS = %w[mapdb_use_portmasters mapdb_use_day_pass].freeze
  # Put off while the map is asked how far it is: go2 takes none of them either, and the day pass looks into your pack.
  TRACK_SHORT = [*TRACK_WAYS, 'mapdb_fwi_trinket', 'mapdb_use_urchins'].freeze
  TRACK_AGAIN = [1, 10, 5].freeze # JOIN again after a second when it is refused, after the tenth time every 5
  TRACK_OPEN = 3 # seconds between two GROUP OPEN of a leader whose group still refuses one of its own
  # Taken by the hand or added, by whom.
  TRACK_HELD = /\A([A-Z][a-z]+) (?:(?:grabs|reaches out and holds|gently takes hold of) your hand\.|clasps your hand tenderly\.|adds you to (?:his|her|their|its|[A-Z][a-z]+'s) group\.)/.freeze
  TRACK_ALARM = [5, 60, 30].freeze # every 5 seconds for the first 60, then every 30

  @track_mates = {}
  @track_held = []
  @track_lock = Mutex.new

  def self.track_folder = File.join(DATA_DIR, XMLData.game.to_s, 'lode_track')
  def self.track_file(name) = name.to_s.match?(TRACK_NAME) ? File.join(track_folder, "#{name}.json") : nil
  def self.track_shared = File.join(track_folder, '_all.json') # (no character has such a name)
  def self.track_mode = TRACK_MODES.key?(settings['map-track']) ? settings['map-track'] : 'off'
  def self.track_me = Char.name.to_s

  # --- the switch, one for every character on this computer -----------------------
  def self.track_set(mode)
    return unless TRACK_MODES.key?(mode)

    settings['map-track'] = @track_mode = mode
    save_settings
    track_share('mode' => mode)
  end

  def self.track_share(more)
    FileUtils.mkdir_p(track_folder)
    File.write(track_shared, JSON.generate((track_shared_read || {}).merge(more)))
  end

  def self.track_shared_read
    said = JSON.parse(File.read(track_shared))
    said if said.is_a?(Hash)
  rescue StandardError
    nil # none yet, or caught while it was being written
  end

  # A change made here (SETTINGS, the map) goes to the others; one made there comes here.
  def self.track_sync
    shared = track_shared_read || {}
    @track_call = shared['call'].is_a?(Numeric) ? shared['call'].to_f : 0.0
    theirs = TRACK_MODES.key?(shared['mode']) ? shared['mode'] : nil
    if @track_mode && track_mode != @track_mode
      track_set(track_mode)
    elsif theirs && theirs != track_mode
      settings['map-track'] = theirs
      save_settings
    end
    @track_mode = track_mode
  end

  # TRACK and GROUP over the map.
  def self.track_click(key)
    track_set(if key == 'map_group' then track_mode == 'group' ? 'track' : 'group'
              else track_mode == 'off' ? 'track' : 'off'
              end)
  end

  # "Bring my group together now": those who parted in town too.
  def self.track_call
    track_set('group') unless track_mode == 'group'
    track_share('call' => Time.now.to_f)
  end

  # --- each look ------------------------------------------------------------------
  def self.track_tick(events, now = Time.now.to_f)
    return if @track_at && (now - @track_at).abs < TRACK_EVERY

    @track_at = now
    # (not by @track_mode: ;lode --map-track sets that while no LODE runs)
    first = !@track_running
    @track_running = true
    track_recall(now) if first
    if track_sync == 'off'
      @track_told ||= first # what an earlier run left goes too
      track_end
    else
      @track_mates = track_read_all(now)
      track_look(now)
      track_remember(now)
      track_judge(now)
      track_work(now)
      track_tell(now)
      track_warn(now)
    end
    shown = [track_view, track_spots]
    return if shown == @track_shown

    @track_shown = shown
    events << [:track]
  end

  # Where I am, and where I just was.
  def self.track_look(now)
    uid = XMLData.room_id.to_i
    @track_spot = { uid: TRACK_UID.cover?(uid) ? uid : nil, room: (Room.current&.id rescue nil) }
    @track_trail = ((@track_trail || []) << [now, @track_spot]).select { |at, _| now - at <= TRACK_TRAIL }
  end

  # Whether two are one room: nil when that cannot be told.
  def self.track_same?(one, other)
    key = %i[uid room].find { |k| one[k] && other[k] }
    key && one[key] == other[key]
  end

  def self.track_here = (GameObj.pcs || []).map { |pc| pc.noun.to_s }

  # Whom I follow (or myself, when I lead), from Lich's own list, which sends
  # nothing. Believed only while they are in the room: it goes stale when the
  # leader teleports away. While I am apart the way back alone ends it, or
  # another leader.
  def self.track_remember(now)
    return if now < @track_settle.to_f

    lead = Group.leader
    here = track_here
    named = lead.respond_to?(:noun) ? lead.noun.to_s : nil
    @track_left = nil if named != @track_left
    return if named && named == @track_left # (Lich still lists who was left: see track_hear)

    if lead.eql?(:self)
      track_follow(track_me, now) if Group.nouns.map(&:to_s).intersect?(here)
    elsif lead && here.include?(lead.noun.to_s) && (@track_apart.nil? || lead.noun.to_s != @track_with)
      track_follow(lead.noun.to_s, now)
    end
    track_mutual
  end

  def self.track_follow(name, now)
    return unless name.match?(TRACK_NAME)

    track_whole if name != @track_with
    @track_with = name
    @track_since = now
  end

  # Two who took hold of each other at once each remember the other as the
  # leader: once they are apart the first by name leads, so only one of them walks.
  def self.track_mutual
    mate = @track_mates[@track_with]
    return unless mate && mate[:with] == track_me && track_me < @track_with && !track_here.include?(@track_with)

    track_whole
    @track_with = track_me
  end

  # The group ended on purpose: nobody is called back.
  def self.track_forget
    track_whole
    @track_with = nil
    @track_settle = Time.now.to_f + TRACK_SETTLE
  end

  def self.track_whole = (@track_apart = @track_differ = @track_why = @track_back = nil)

  # Whether I was left behind: nil, 'quiet' (we parted in town, where each
  # has errands of their own: no alarm, and time to come back first) or 'lost'.
  def self.track_judge(now)
    lead = @track_with
    return track_whole if lead.nil? || lead == track_me

    mate = @track_mates[lead]
    unless mate
      @track_silent ||= now
      track_forget if now - @track_silent > TRACK_GONE
      return
    end
    @track_silent = nil
    # (the dead are out of the group: who was with them may go for help)
    return track_forget if mate[:dead] || mate[:ended] >= @track_since.to_f || (mate[:with] && ![lead, track_me].include?(mate[:with]))

    both = track_here.include?(lead) ? @track_spot : @track_trail.reverse.map(&:last).find { |spot| track_same?(spot, mate) }
    if both
      @track_differ = nil
      @track_back ||= now
      @track_home = both[:room] unless @track_apart # (not where I am by now: I may be the one who walked off)
    elsif track_same?(@track_spot, mate) == false
      @track_back = nil
      @track_differ ||= now
    end
    track_stand(mate, now)
    return @track_apart = @track_why = nil unless track_mode == 'group'

    if @track_apart.nil? && @track_differ && now - @track_differ >= TRACK_APART
      @track_apart = track_town?(@track_home) ? 'quiet' : 'lost'
      @track_apart_at = now
    elsif @track_apart == 'quiet' && track_called?
      @track_apart = 'lost'
    end
  end

  # "Bring my group to its leader now" was said since we parted.
  def self.track_called? = @track_call.to_f > @track_apart_at.to_f

  # Since when neither of us has moved, nor I been on an errand.
  def self.track_stand(mate, now)
    both = [@track_spot, mate.values_at(:uid, :room)]
    return if both == @track_both && Script.running.none? { |s| TRACK_ERRANDS.include?(s.name.to_s.downcase) }

    @track_why = nil if @track_apart == 'quiet'
    @track_far = nil
    @track_both = both
    @track_stood = now
  end

  # Parted in town and done there: time to go back.
  def self.track_idle?(now)
    @track_apart == 'quiet' && (@track_far.nil? || @track_far != @track_both) && @track_differ && @track_stood && now - [@track_stood, @track_apart_at].max >= TRACK_IDLE
  end

  # Another town can be a day's walk through anything.
  def self.track_near?(mate) = track_on_foot { track_short_way?(mate) }

  # @track_far is for the two rooms that were asked about: one of us may have moved since.
  def self.track_too_far(both)
    @track_far = both
    @track_why = 'far' if both == @track_both
  end

  def self.track_on_foot
    seeking = $go2_use_seeking
    were = TRACK_SHORT.to_h { |key| [key, UserVars.public_send(key)] }.select { |_, on| on }
    $go2_use_seeking = false
    were.each_key { |key| UserVars.public_send("#{key}=", nil) }
    yield
  ensure
    (were || {}).each { |key, was| UserVars.public_send("#{key}=", was) }
    $go2_use_seeking = seeking
  end

  def self.track_short_way?(mate)
    from = Room[@track_spot[:room]] or return false
    to = track_room(mate) or return false
    way = from.path_to(to) or return false
    Map.estimate_time([from.id, *way]) <= TRACK_NEAR
  rescue StandardError
    false
  end

  # A bank, a shop or an inn within a few plain steps.
  def self.track_town?(id)
    return false unless id
    return @track_town[1] if @track_town && @track_town[0] == id

    steps = { id => 0 }
    line = [id]
    found = false
    while (at = line.shift)
      room = Room[at] or next
      break found = true if (room.tags || []).intersect?(TRACK_TOWN_TAGS)
      next if steps[at] >= TRACK_TOWN_STEPS

      (room.wayto || {}).each do |to, way|
        next if !way.is_a?(String) || steps.key?(to.to_i)

        steps[to.to_i] = steps[at] + 1
        line << to.to_i
      end
    end
    @track_town = [id, found]
    found
  end

  # The game's own words for a group that ended on purpose, which come before anyone walks off.
  def self.track_hear(chunk)
    return unless @track_mode && @track_mode != 'off' && (chunk.include?('group') || chunk.include?('your hand') || chunk.include?('You join'))

    chunk.each_line do |line|
      next unless line.include?('group') || line.include?('your hand') || line.include?('You join')

      case line.gsub(/<[^>]*>/, '').strip
      when /\ABut you are not in a group\./
        # Not in it any more, and told to LEAVE all the same: it is to stay where it
        # is. Lich does not read this line and can go on naming that leader.
        lead = Group.leader
        @track_left = lead.noun.to_s if lead.respond_to?(:noun)
        track_forget
      when /\AYou join [A-Z][a-z]+\./ then @track_left = nil
      when /\AYou leave [A-Z][a-z]+'s group\./, /\A(?:[A-Z][a-z]+) removes you from (?:the|his|her|their|its) group/ then track_forget
      when /\A([A-Z][a-z]+) disbands (?:his|her|their|its) group/ then track_forget if Regexp.last_match(1) == @track_with
      when /\AYou disband your group\./, /\AYou have no group to disband\./
        # (my followers may be elsewhere and not hear it: my file tells them)
        @track_ended = Time.now.to_f
        track_forget
      when TRACK_HELD # the leader was quicker than my JOIN
        @track_left = nil
        if @track_apart && Regexp.last_match(1) == @track_with
          @track_since = Time.now.to_f
          track_whole
        end
      when /\A[A-Z][a-z]+ designates you as the new leader of the group/
        track_follow(track_me, Time.now.to_f)
      end
    end
  end

  # --- the files --------------------------------------------------------------------
  def self.track_tell(now)
    path = track_file(track_me) or return
    said = { 'dead' => track_stuck == 'dead', 'uid' => @track_spot[:uid], 'room' => @track_spot[:room], 'with' => @track_with, 'ended' => @track_ended.to_f, 'apart' => @track_apart, 'why' => @track_why }
    return if @track_told && said == @track_told[0] && now - @track_told[1] < TRACK_STILL

    FileUtils.mkdir_p(track_folder)
    File.write(path, JSON.generate(said.merge('at' => now, 'since' => @track_since.to_f)))
    @track_told = [said, now]
  end

  # The others: { name => what its file says }, the fresh ones only. Nothing in a file is trusted.
  def self.track_read_all(now)
    names = Dir.children(track_folder).filter_map { |f| f[/\A([A-Z][A-Za-z]{1,29})\.json\z/, 1] } - [track_me]
    names.sort.to_h { |name| [name, track_read(name) || @track_mates[name]] }.select { |_, mate| mate && (now - mate[:at]).abs <= TRACK_STALE }
  rescue SystemCallError
    {}
  end

  def self.track_read(name)
    said = JSON.parse(File.read(track_file(name)))
    return unless said.is_a?(Hash) && said['at'].is_a?(Numeric)

    num = ->(key, range) { said[key] if said[key].is_a?(Integer) && range.cover?(said[key]) }
    { name: name, at: said['at'].to_f, dead: said['dead'] == true, uid: num.('uid', TRACK_UID), room: num.('room', TRACK_ROOM),
      with: (said['with'] if said['with'].is_a?(String) && said['with'].match?(TRACK_NAME)),
      since: said['since'].is_a?(Numeric) ? said['since'].to_f : 0.0, ended: said['ended'].is_a?(Numeric) ? said['ended'].to_f : 0.0,
      apart: (said['apart'] if %w[quiet lost].include?(said['apart'])), why: (said['why'] if TRACK_WHY.key?(said['why'])) }
  rescue StandardError
    nil # caught while it was being written: what it said before
  end

  # LODE started again while I was apart: my own last file still says from whom.
  def self.track_recall(now)
    said = track_read(track_me) if track_file(track_me)
    return unless said && said[:apart] && said[:with] && said[:with] != track_me && (now - said[:at]).between?(0, TRACK_RECALL)

    @track_with, @track_since, @track_apart, @track_apart_at = said[:with], said[:since], said[:apart], now
  end

  # The room of Lich's map a file means.
  def self.track_room(mate)
    return mate[:room] if mate[:room] && Room[mate[:room]]

    mate[:uid] && (Map.ids_from_uid(mate[:uid]) || []).first
  end

  # --- what is shown ------------------------------------------------------------------
  # Where each of my other characters is: [[name, room, apart]].
  def self.track_spots
    return [] if track_mode == 'off'

    @track_mates.values.filter_map { |mate| (id = track_room(mate)) && [mate[:name], id, mate[:apart] == 'lost'] }
  end

  # Who of my group is apart: { lost: [words], quiet: [words] }, or nil.
  def self.track_view
    return nil unless track_mode == 'group'

    mine = { name: track_me, with: @track_with, apart: @track_apart, why: @track_why, **(@track_spot || {}) }
    lead = @track_with || track_me
    away = [mine, *@track_mates.values].select { |one| one[:apart] && one[:with] == lead && one[:name] != lead }
    return nil if away.empty?

    lost, quiet = away.partition { |one| one[:apart] == 'lost' }
    { lost: lost.map { |one| track_words(one, lead) }, quiet: quiet.map { |one| track_town_words(one, lead) }, names: lost.map { |one| one[:name] } }
  end

  def self.track_town_words(one, lead)
    "#{one[:name]} and #{lead} parted in town: #{one[:why] == 'far' ? TRACK_WHY['far'] : "goes back when both stand still for #{TRACK_IDLE} seconds"}"
  end

  def self.track_words(one, lead)
    id = track_room(one)
    title = id && Room[id].title&.first.to_s.delete('[]').strip
    where = id ? "#{title.to_s.empty? ? 'room' : title} ##{id}" : 'a room not on the map'
    ["#{one[:name]}: #{where}", one[:why] && format(TRACK_WHY[one[:why]], lead)].compact.join(', ')
  end

  # Read aloud only when you have reading on (reader_notice speaks whatever is set).
  def self.track_say(text) = reader_on? ? reader_notice(text) : msg(text)

  # The words once, and the alarm until all are back.
  def self.track_warn(now)
    track_open(now)
    names = (track_view || {})[:names] || []
    if names.empty?
      # (not for one who logged off, or left the group)
      lead = @track_with || track_me
      back = @track_alarm && @track_alarm[:names].all? { |name| name == track_me ? @track_with : @track_mates.dig(name, :with) == lead }
      # (nor while one has only stopped following: too far for it to walk)
      track_say('Your group is together again.') if back && track_mode == 'group' && track_view.nil?
      return @track_alarm = nil
    end
    fresh = names - (@track_alarm ? @track_alarm[:names] : [])
    @track_alarm ||= { from: now, due: now }
    @track_alarm[:names] = names
    track_say("YOUR GROUP IS SEPARATED. #{track_view[:lost].join('; ')}") if fresh.any?
    return if now < @track_alarm[:due]

    soon, first, late = TRACK_ALARM
    @track_alarm[:due] = now + (now - @track_alarm[:from] < first ? soon : late)
    alert('apart')
  end

  # The leader's one part in it: a closed group lets nobody join. Lich does not
  # hear a GROUP CLOSE, so it is opened at once whatever it was, and again if
  # one of mine is still refused.
  def self.track_open(now)
    return unless track_mode == 'group' && (@track_with.nil? || @track_with == track_me)

    mine = @track_mates.values.select { |one| one[:apart] && one[:with] == track_me }
    first = @track_alarm.nil? && mine.any? { |one| one[:apart] == 'lost' }
    again = mine.any? { |one| one[:why] == 'closed' } && now - @track_opened.to_f >= TRACK_OPEN
    return unless first || again

    @track_opened = now
    put 'group open'
  end

  # --- the way back, a follower's own ---------------------------------------------------
  def self.track_work(now)
    return unless @track_apart == 'lost' || track_idle?(now) || (@track_apart == 'quiet' && @track_back && now - @track_back >= 5) # (back together: only to join)
    return if track_busy? || (@track_began && now - @track_began < 5) || !defined?(SubScript)

    @track_began = now
    # (a script of its own: the walk and JOIN wait for the game, and the window must not)
    @track_job = SubScript.start(parent: nil, quiet: true) { track_regroup }
  end

  def self.track_busy? = (@track_job && @track_job.running? ? true : false)
  def self.track_wanted? = track_mode == 'group' && !@track_apart.nil? && !@track_with.nil?

  def self.track_regroup
    fails = refused = 0
    if (town = track_idle?(Time.now.to_f))
      both = @track_both
      mate = @track_mates[@track_with] or return # (its LODE starts again: asked later)
      asked = track_room(mate)
      return track_too_far(both) unless track_near?(mate)

      @track_apart = 'lost' if track_wanted?
    end
    while track_wanted?
      track_pause if @track_apart == 'lost'
      mate = @track_mates[@track_with]
      stuck = track_stuck
      if mate.nil? || stuck
        track_wait(stuck, 1)
      elsif (pc = (GameObj.pcs || []).find { |one| one.noun.to_s == @track_with })
        break track_whole if track_join(pc)

        unless track_here.include?(@track_with) # gone on meanwhile: after them
          track_wait(nil, 0.5)
          next
        end
        refused += 1
        soon, tries, late = TRACK_AGAIN
        track_wait('closed', refused < tries ? soon : late)
      elsif track_same?(@track_spot, mate) || (@track_spot[:room] && track_room(mate) == @track_spot[:room]) # (one room of the map can be several of the game's)
        track_wait('hidden', 1)
      elsif @track_apart == 'quiet'
        break # the leader went on
      elsif (to = track_room(mate)).nil?
        track_wait('unmapped', 2)
      elsif town && to != asked && !track_called? && !track_near?(mate)
        # The leader went on meanwhile, a long way: back to what it was before the walk.
        @track_apart = 'quiet'
        break track_too_far(@track_both)
      elsif track_walk(asked = to)
        fails = 0
      else
        fails += 1
        track_wait(fails >= 3 ? 'noway' : 'walking', fails >= 3 ? 10 : 1)
      end
    end
  ensure
    track_release
  end

  def self.track_wait(why, secs)
    @track_why = why
    sleep secs
  end

  def self.track_stuck
    said = XMLData.indicator || {}
    TRACK_ICONS.find { |icon, _| said[icon] == 'y' }&.last
  end

  # A dead leader cannot be joined: being there is all there is to do.
  def self.track_join(pc)
    return true if pc.status.to_s.include?('dead')

    waitrt?
    name = pc.noun.to_s
    # (not Group.join: it does not know this refusal and waits 3 seconds for another answer)
    said = dothistimeout("join #{name}", 3, /^You join #{name}|already a member of #{name}'s group|^#{name} does not let you join|^#{name}'s group status is closed|^What were you referring to/)
    said.to_s.match?(/^You join|already a member/)
  end

  # Walks to the leader's room as its file had it; when the leader has gone on
  # and stayed elsewhere for 2 seconds, the course is changed at once.
  # @return [Boolean] false when it got nowhere
  def self.track_walk(to)
    track_stop_go2
    @track_why = 'walking'
    track_ways_off
    @track_go = start_script('go2', [to.to_s, *TRACK_GO2])
    return false unless @track_go

    moved = nil
    while @track_go.running?
      sleep 0.25
      mate = @track_mates[@track_with]
      stuck = track_stuck
      break unless track_wanted? && mate && stuck != 'dead'
      break if track_here.include?(@track_with)

      @track_why = stuck || 'walking'
      now = Time.now.to_f
      moved = track_room(mate) == to ? nil : moved || now
      break if moved && now - moved >= 2
    end
    done = moved || track_here.include?(@track_with) || (Room.current&.id rescue nil) == to
    track_stop_go2
    done ? true : false
  end

  # What you chose for go2 is back as soon as the walk is over.
  def self.track_ways_off
    @track_ways ||= TRACK_WAYS.to_h { |key| [key, UserVars.public_send(key)] }.select { |_, on| on }
    @track_ways.each_key { |key| UserVars.public_send("#{key}=", false) }
  end

  def self.track_ways_back
    ways = @track_ways
    @track_ways = nil
    (ways || {}).each { |key, was| UserVars.public_send("#{key}=", was) }
  end

  # Lich starts no second go2, and a killed one is in the way until it has finished.
  def self.track_stop_go2
    Script.running.select { |s| s.name.to_s == 'go2' }.each do |s|
      s.kill
      s.join(10) if s.respond_to?(:join)
    end
    @track_go = nil
    track_ways_back
  end

  # What ;pa would pause, but for what heals or keeps watch. Only those paused here run again after.
  def self.track_pause
    return if @track_paused

    @track_paused = true
    Script.running.each do |s|
      next if s.no_pause_all || s.paused? || TRACK_KEEP.include?(s.name.to_s.downcase) || (defined?(SubScript) && s.is_a?(SubScript))

      @track_lock.synchronize { @track_held << s } if s.pause
    end
  end

  def self.track_release
    go = @track_go
    @track_go = nil
    go.kill if go&.running?
    track_ways_back
    held = @track_lock.synchronize { @track_held.slice!(0..) }
    @track_paused = nil
    held.each { |s| s.unpause if s.running? && s.paused? }
  end

  # --- the end ------------------------------------------------------------------------
  # Switched off, or LODE stops: what was paused runs again and my file goes,
  # but for one who was apart when LODE stopped (track_recall).
  def self.track_end(stops: false)
    stays = stops && @track_apart
    job = @track_job
    @track_job = nil
    track_whole
    @track_with = @track_alarm = @track_trail = @track_silent = @track_home = nil
    @track_mates = {}
    job.kill if job&.running?
    track_release
    path = @track_told && !stays && track_file(track_me)
    @track_told = nil
    @track_mode = @track_running = nil if stops # (Lich keeps this module: the next ;lode is a first look again)
    File.delete(path) if path && File.exist?(path)
  end
end
