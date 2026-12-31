# Experience, bounty points and the day's totals.

module Lode
  # --- game state, ported from uberbar_eo ---------------------------------

  def self.bounty_points
    pts = if defined?(BountyHUD) then BountyHUD.metadata.dig(:earned, :recent)
          else UserVars.bank_bounty_per_day
          end
    pts.is_a?(Numeric) ? pts : 0
  rescue StandardError
    0
  end

  def self.daily_silvers
    silver = if defined?(Ledger) then Ledger::Character.daily
             else UserVars.bank_silver_per_day
             end
    silver.is_a?(Numeric) ? silver : 0
  rescue StandardError
    0
  end

  def self.resources_known?
    case Stats.prof
    when 'Bard' then Spell[1030].known?
    when 'Cleric' then Spell[330].known?
    when 'Empath' then Spell[1135].known?
    when 'Paladin' then Spell[1620].known?
    when 'Ranger' then Spell[620].known?
    when 'Sorcerer' then Spell[735].known?
    when 'Wizard' then Spell[925].known?
    when 'Monk', 'Rogue', 'Warrior' then Stats.level >= 20
    else false
    end
  rescue StandardError
    false
  end

  # "+50% base experience until 1/4/2027 at 11:13 elven time standard" (US Eastern).
  EXP_SCROLL_RX = %r{You currently are enlightened, earning \+50% base experience until (\d{1,2})/(\d{1,2})/(\d{4}) at (\d{1,2}):(\d{2}) elven time standard\.}

  def self.scroll_expiry(line)
    match = EXP_SCROLL_RX.match(line)
    return unless match

    month, day, year, hour, minute = match.captures.map(&:to_i)
    begin
      require 'tzinfo'
      TZInfo::Timezone.get('America/New_York').local_time(year, month, day, hour, minute).getlocal
    rescue LoadError, StandardError
      Time.new(year, month, day, hour, minute)
    end
  end

  def self.countdown(seconds)
    return 'now' if seconds <= 0
    return "#{seconds / 86_400}d" if seconds >= 86_400
    return "#{seconds / 3600}h" if seconds >= 3600

    "#{[seconds / 60, 1].max}m"
  end

  # Lumnis, Fash'lo'nae, RPA and the 50% scroll, worked out here as
  # eexp_sagapanel does it: the game's mind bar (rpa, lumnis and fashlonae
  # in the expr dialog), Fash'lo'nae's start and end lines, a quiet LUMNIS
  # INFO for the stage and when it refreshes, and our own EXP check (RPA and
  # the scroll).
  LUMNIS_TIERS = { 'doubled' => 2, 'tripled' => 3, 'quadrupled' => 4, 'quintupled' => 5 }.freeze
  LUMNIS_TIER_RX = /You have ([\d,]+) points? of (tripled|doubled|quadrupled|quintupled) experience (?:remaining\b|followed by [\d,]+ points? of \w+ experience)/.freeze
  LUMNIS_REPORT_START = /\A(?:\s|<[^>]*>)*(?:#{LUMNIS_TIER_RX}|Your Gift of Lumnis (?:has expired|will restart)|Because your account is free,)/.freeze
  LUMNIS_RESTART_RX = /Your Gift of Lumnis will restart as soon as you (?:gain|absorb) experience/.freeze
  TUTELAGE_ELIGIBLE_RX = /You are receiving Fash'lo'nae's Tutelage with [\d,]+ day(?:s|\(s\))? remaining\./.freeze
  TUTELAGE_INELIGIBLE_RX = /You are not presently receiving Fash'lo'nae's Tutelage\./.freeze
  TUTELAGE_ON_RX = /You feel a heightened understanding of events around you\./.freeze
  TUTELAGE_OFF_RX = /The feeling of heightened understanding departs, leaving behind a cold hunger for forbidden knowledge that is slow to fade\./.freeze
  RPA_RX = /Your recent adventures echo powerfully in your mind\./.freeze
  EXP_HOOK = 'lode_exp'.freeze
  LUMNIS_POLL = 20 * 60 # seconds between LUMNIS INFO checks, as eexp refreshes

  def self.bonus_data = (@bonus_data ||= {})

  def self.exp_bonuses
    d = bonus_data
    now = Time.now
    stage = d[:lumnis_stage]
    num = d[:lumnis_stage_num]
    reset = d[:lumnis_reset_at].is_a?(Time) ? ", resets in #{countdown((d[:lumnis_reset_at] - now).to_i)}" : ''
    lum_tip = stage ? "Gift of Lumnis: #{stage}#{" (x#{num})" if num}#{reset}" : 'Gift of Lumnis: not known yet'
    fash = d[:fashlonae_state]
    scroll = @scroll_until
    scroll = nil unless scroll.is_a?(Time) && scroll > now
    rpa = d.key?(:rpa) ? d[:rpa] : nil
    [
      [:lum, num ? "LUM x#{num}" : 'LUM', !num.nil? || stage == 'Active', lum_tip],
      [:fash, 'FASH', fash == 'active', "Fash'lo'nae's Tutelage: #{fash ? fash.capitalize : 'not known yet'}"],
      [:rpa, 'RPA', rpa == true, rpa.nil? ? 'RPA: not known yet' : "RPA: #{rpa ? 'active' : 'off'}"],
      [:scroll, '50%', !scroll.nil?,
       scroll ? "50% exp scroll: until #{scroll.strftime('%m/%d %-I:%M%P')} (#{countdown((scroll - now).to_i)} left)" : '50% exp scroll: none']
    ]
  rescue StandardError => e
    debug "exp bonuses: #{e.message}"
    nil
  end

  def self.watch_exp
    DownstreamHook.remove(EXP_HOOK) rescue nil
    DownstreamHook.add(EXP_HOOK, proc do |line|
      begin
        exp_observe(line) if line.is_a?(String)
      rescue StandardError => e
        debug "exp hook: #{e.message}"
      end
      line
    end, persist: false)
  end

  # The mind bar (several dialogs can share one string, so it is read from
  # the expr block itself) and Fash'lo'nae's start and end lines.
  def self.exp_observe(line)
    if line.include?('mindState')
      line.scan(%r{<dialogData\b[^>]*\sid=['"]expr['"][^>]*>(.*?)</dialogData>}m) do |(dialog)|
        mind = dialog[/<progressBar\b[^>]*\sid=['"]mindState['"][^>]*>/]
        observe_mind(mind) if mind
      end
    end
    return unless line.include?('heightened understanding')

    d = bonus_data
    if line.match?(TUTELAGE_ON_RX)
      # Tutelage only starts once the Gift of Lumnis is over for the week.
      d[:fashlonae_state] = 'active'
      d[:fashlonae_raw] = 2
      lumnis_over_for_tutelage
    elsif line.match?(TUTELAGE_OFF_RX)
      # The burst fading leaves the Tutelage window open: it can start again.
      d[:fashlonae_state] = 'eligible'
      d[:fashlonae_raw] = 1
    end
  end

  def self.xml_number(tag, name)
    value = tag[/\s#{name}=['"]([^'"]*)['"]/, 1].to_s.delete(',')
    value.to_i if value.match?(/\A\d+\z/)
  end

  def self.observe_mind(mind)
    d = bonus_data
    d[:rpa] = mind[/\srpa=['"]([^'"]*)['"]/, 1].to_f.positive?
    tier = xml_number(mind, 'lumnis')
    tutelage = xml_number(mind, 'fashlonae')
    d[:fashlonae_raw] = tutelage
    if tutelage == 2
      d[:fashlonae_state] = 'active'
      lumnis_over_for_tutelage
    elsif LUMNIS_TIERS.value?(tier)
      if d[:lumnis_stage_num] != tier
        d[:lumnis_stage] = 'Active'
        @lumnis_wanted = true
      end
      d[:lumnis_stage_num] = tier
      d[:lumnis_cycle_active] = true
      d[:fashlonae_state] = 'ineligible'
    else
      if d[:lumnis_cycle_active]
        d[:lumnis_stage] = 'Inactive'
        d[:lumnis_stage_num] = nil
        d[:lumnis_cycle_active] = false
        @lumnis_wanted = true
      end
      # A redeemed, inactive orb does not make you eligible on its own.
      if tutelage == 1 && d[:fashlonae_state] == 'active'
        d[:fashlonae_state] = 'eligible'
      elsif tutelage.nil? || tutelage.zero?
        d[:fashlonae_state] = 'ineligible'
      end
    end
  end

  def self.lumnis_over_for_tutelage
    d = bonus_data
    return unless %w[eligible active].include?(d[:fashlonae_state])

    d[:lumnis_cycle_active] = false
    d[:lumnis_stage] = 'Expired this week'
    d[:lumnis_stage_num] = nil
  end

  # At the start, every LUMNIS_POLL seconds, and soon after the mind bar
  # shows the tier change (not more than every 30 seconds).
  def self.lumnis_due?
    return true unless @lumnis_checked

    elapsed = Time.now - @lumnis_checked
    elapsed > LUMNIS_POLL || (@lumnis_wanted && elapsed > 30)
  end

  def self.check_lumnis
    @lumnis_checked = Time.now
    @lumnis_wanted = false
    parse_lumnis(Lich::Util.quiet_command_xml('lumnis info', LUMNIS_REPORT_START, /<prompt/))
  end

  # The LUMNIS INFO reply: the stage, when it refreshes, and Fash'lo'nae.
  def self.parse_lumnis(lines, now: Time.now)
    d = bonus_data
    text = Array(lines).join("\n").gsub(/<[^>]*>/, '')
    tier_match = text.match(/^\s*#{LUMNIS_TIER_RX}/)
    ready = text.match?(LUMNIS_RESTART_RX)
    stage, tier = if tier_match
                    ["#{tier_match[1]} pts", LUMNIS_TIERS[tier_match[2]]]
                  elsif ready
                    ['Ready (restarts on next exp)', nil]
                  elsif text.include?('Your Gift of Lumnis has expired for this week.')
                    ['Expired this week', nil]
                  elsif text.include?('Because your account is free,')
                    ['Unavailable', nil]
                  end
    return false unless stage

    d[:lumnis_stage] = stage
    d[:lumnis_stage_num] = tier
    d[:lumnis_cycle_active] = !tier.nil?
    time_part = text[/It is scheduled to refresh in ([^.]+)/, 1]
    d[:lumnis_reset_at] = if ready
                            now
                          elsif time_part
                            now + { day: 86_400, hour: 3600, minute: 60, second: 1 }.sum do |unit, secs|
                              time_part[/(\d[\d,]*)\s+#{unit}s?\b/, 1].to_s.delete(',').to_i * secs
                            end
                          end
    if text.match?(/^\s*#{TUTELAGE_INELIGIBLE_RX}/)
      d[:fashlonae_state] = 'ineligible'
    elsif text.match?(/^\s*#{TUTELAGE_ELIGIBLE_RX}/)
      d[:fashlonae_state] = d[:fashlonae_raw] == 2 ? 'active' : 'eligible'
      lumnis_over_for_tutelage
    end
    true
  end

  def self.check_experience
    rpa = false
    whole = false
    Lich::Util.quiet_command_xml('exp', %r{<output class="mono"/>}, /<prompt time=/).each do |line|
      @asc[:next_atp] = Regexp.last_match(1).delete(',').to_i if line =~ /Exp to next ATP: ([\d,]+)/i
      @asc[:total_points] = Regexp.last_match(1).delete(',').to_i if line =~ /ATPs: ([\d,]+)/i
      @scroll_seen = scroll_expiry(line) || @scroll_seen
      rpa ||= line.match?(RPA_RX)
      whole ||= line.include?('<prompt')
    end
    bonus_data[:rpa] = rpa if whole
    @scroll_until = @scroll_seen
    @scroll_seen = nil
  end

  # Runs a quiet check (EXP, RESOURCE, LUMNIS, GEM ONSLAUGHT) on a thread of
  # its own, one at a time: each waits up to seconds for its answer, and
  # the main loop, which sends what you type, must not wait with it.
  # @return [Boolean] whether it started (false while one still runs)
  def self.quiet_job(&blk)
    return false if @quiet_job&.alive?

    @quiet_job = Thread.new do
      blk.call
    rescue StandardError => e
      debug "quiet check failed: #{e.message}"
    end
    true
  end

  def self.periodic_checks
    s = settings
    check_experience if s['display-fxp'] || s['display-atp'] || s['display-tp'] || s['display-percentcap'] || bar_group_on?('display-bonuses')
    check_lumnis if s['bar-lum'] != false && lumnis_due?
    if bar_group_on?('display-resources') || s['display-favor'] || (s['display-shadow-essence'] && Stats.prof.to_s == 'Sorcerer')
      Lich::Util.quiet_command_xml('resource', %r{<output class="mono"/>}, /<prompt time=/)
    end
    @resources_known = resources_known?
  rescue StandardError => e
    debug "periodic check failed: #{e.message}"
  end

  def self.reset_day_if_needed
    now = Time.now
    UserVars.uberbar_date = now - (3600 * 24) if UserVars.uberbar_date.nil?
    UserVars.uberbar_xp_per_day ||= 0
    return unless now.hour > 5 && UserVars.uberbar_day != now.day && UserVars.uberbar_xp_per_day != 0

    UserVars.uberbar_xp_per_day = 0
    UserVars.uberbar_day = now.day
    UserVars.uberbar_date = now
    UserVars.save
  end

  # Experience pulse bookkeeping, as uberbar_eo's check_experience_changes.
  def self.experience_tick
    text = XMLData.next_level_text
    return if @exp[:seen_text] == text && Experience.axp == @asc[:experience]

    @asc[:pulse] = Experience.axp - @asc[:experience] if @asc[:experience] != 0
    @asc[:experience] = Experience.axp
    current = text.to_s.delete('^0-9').to_i
    if Stats.level == 100
      until_tp = ((current / 2500) + 1) * 2500 - current
      @exp[:value] = 100 - (until_tp / 25)
      @exp[:text] = "#{until_tp} until TP"
    else
      @exp[:value] = XMLData.next_level_value.to_i
      @exp[:text] = format('Level: %2s  (%s%%)   %6s TNL', Stats.level, @exp[:value], current)
    end
    gained = (@exp[:old] - current).abs
    gained = 0 if gained > 2499
    if @exp[:first]
      @exp[:first] = false
      @exp[:start] = Time.now - 1
      @exp[:total] = 0
      gained = 0
    end
    @exp[:last_pulse] = gained
    total = gained + @asc[:pulse]
    @exp[:total] += total
    unless Script.running?('uberbar_eo') || Script.running?('uberbar_webui') # either counts Today itself
      UserVars.uberbar_xp_per_day = UserVars.uberbar_xp_per_day.to_i + total
      UserVars.save
    end
    hours = (Time.now - @exp[:start]) / 3600.0
    @exp[:per_hour] = hours.positive? ? (@exp[:total] / hours).to_i : 0
    @exp[:old] = current
    @exp[:seen_text] = text
    return unless settings['display-loudxp'] && gained.positive?

    echo format('********  %2s EXP Gained this Pulse ********* (%2s)+', gained, Time.now.strftime('%X'))
  end

  def self.wounds
    BODY.keys.to_h { |area| [area, [Wounds.send(area).to_i, Scars.send(area).to_i]] }
  rescue StandardError
    {}
  end
end
