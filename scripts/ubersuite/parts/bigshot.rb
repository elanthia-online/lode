# Pick, start and stop a Bigshot profile.

module UberSuiteWebUI
  # --- the Bigshot part (L6) ---------------------------------------------------
  # Bigshot's saved profiles (data/<game>/<name>/bigshot_profiles/*.yaml, as
  # its setup window saves them), the one in use lit. Picking one loads it
  # as bigshot's own Load Profile does; while bigshot hunts it is stopped
  # and started again with the new profile (bigshot-restart), as it was
  # started. HUNT and STOP start and stop it; SETUP opens bigshot's own
  # window, where profiles are made and changed. Bigshot itself is not
  # changed: a profile whose name has spaces loads here too, which its
  # ;bigshot profile load cannot do.
  BIGSHOT_START = [240, 240].freeze # its size when first shown: room for ten profiles
  BIGSHOT_COL = 150 # the narrowest a profile's column gets
  BIGSHOT_LOOK = 5 # seconds between looks at the profiles folder
  BIGSHOT_STOP_WAIT = 10 # seconds a stopping bigshot is given to finish
  BIGSHOT_SETUP_WHILE_HUNTING = 'Stop hunting first.'.freeze
  # Bigshot run this way is not hunting: its setup window and its one-shot commands.
  BIGSHOT_NOT_HUNTING = /\A(?:setup|profile|display|help|debug)/i

  def self.bigshot_dir = File.join($data_dir, XMLData.game, Char.name, 'bigshot_profiles')

  # The profiles' names, sorted, the folder read again every BIGSHOT_LOOK seconds.
  def self.bigshot_profiles
    now = Time.now.to_f
    return @bigshot_profiles if @bigshot_profiles && now - @bigshot_looked.to_f < BIGSHOT_LOOK

    @bigshot_looked = now
    dir = bigshot_dir
    names = Dir.exist?(dir) ? Dir.children(dir).select { |n| n.end_with?('.yaml') }.map { |n| n.delete_suffix('.yaml') } : []
    @bigshot_profiles = names.sort_by(&:downcase).freeze
  end

  # The bigshot running, as [hunting script or nil, setup script or nil].
  def self.bigshot_scripts
    mine = Script.running.select { |scr| scr && scr.name.to_s.downcase == 'bigshot' }
    setup, other = mine.partition { |scr| Array(scr.vars)[1].to_s =~ /\Asetup/i }
    [other.find { |scr| Array(scr.vars)[1].to_s !~ BIGSHOT_NOT_HUNTING }, setup.first]
  end

  # The profile bigshot last loaded or saved (its own profile_current).
  def self.bigshot_current
    op = UserVars.op
    op.is_a?(Hash) ? op['profile_current'].to_s : ''
  end

  # The part's state while it shows (nil otherwise, so a hidden part costs nothing).
  def self.bigshot_state(l6)
    return nil unless part_shown?(l6, 'bigshot')

    hunt, setup = bigshot_scripts
    @bigshot_shown = bigshot_profiles
    { profiles: @bigshot_shown, current: bigshot_current, hunting: hunt ? true : false, setup: setup ? true : false,
      busy: @bigshot_busy, restart: settings['bigshot-restart'] != false }
  end

  def self.bigshot_layers(l, src, bs, w, _h)
    bs ||= {}
    section(l, 0, 'BIGSHOT', w: w)
    y = no_titles? ? 2 : title_px + 2
    busy = bs[:busy] ? true : false
    buttons = if bs[:hunting] then [['STOP', 'bgs_stop', 'Stop hunting']]
              else [['HUNT', 'bgs_hunt', bs[:current].to_s.empty? ? 'Start bigshot' : "Start bigshot with #{bs[:current]}"]]
              end
    setup_tip = if bs[:hunting] then BIGSHOT_SETUP_WHILE_HUNTING
                elsif bs[:setup] then 'Bigshot\'s setup window is open'
                else 'Open bigshot\'s setup window, to make or change profiles'
                end
    buttons << ['SETUP', 'bgs_setup', setup_tip]
    x = 4
    buttons.each do |text, key, tip|
      cw = chip_width(text) + 8
      setup_blocked = key == 'bgs_setup' && bs[:hunting] == true
      chip(l, src, x, y, cw, text, false, key: key, tip: tip, dim: busy || setup_blocked, activates: !busy || setup_blocked)
      x += cw + 4
    end
    status = if busy then bs[:busy]
             elsif bs[:hunting] then bs[:current].to_s.empty? ? 'Hunting' : "Hunting: #{bs[:current]}"
             elsif bs[:setup] then 'Setup window open'
             else 'Not hunting'
             end
    label(l, x + 2, y, w - x - 6, chip_h, clip_w(status, w - x - 6, BODY_SIZE), bs[:hunting] ? GOLD : CAPTION, size: BODY_SIZE)
    y += chip_h + 6
    profiles = Array(bs[:profiles])
    if profiles.empty?
      label(l, 4, y, w - 8, row_px, clip_w('No saved profiles yet: SETUP, then Save Current Settings as...', w - 8, BODY_SIZE), CAPTION,
            size: BODY_SIZE)
      return
    end
    cols = [(w - 8) / BIGSHOT_COL, 1].max
    cw = (w - 8) / cols
    current = bs[:current].to_s.downcase
    profiles.each_with_index do |name, i|
      px = 4 + cw * (i % cols)
      py = y + (chip_h + 4) * (i / cols)
      lit = name.downcase == current
      tip = if lit then "#{name}: in use"
            elsif bs[:hunting] && bs[:restart] then "Hunt with #{name} (bigshot restarts)"
            else "Use #{name}"
            end
      chip(l, src, px, py, cw - 4, clip_w(name, cw - 4 - chip_pad, chip_size, strong: true), lit, key: "bgs_p_#{i}", tip: tip,
                                                                                           dim: busy)
    end
  end

  def self.bigshot_click(region)
    hunt, setup = bigshot_scripts if region == 'bgs_setup'
    return msg(BIGSHOT_SETUP_WHILE_HUNTING) if hunt
    return msg("Bigshot: #{@bigshot_busy}, wait a moment.") if @bigshot_busy

    case region
    when 'bgs_hunt' then bigshot_job('Starting') { bigshot_start([]) }
    when 'bgs_stop' then bigshot_job('Stopping') { bigshot_stop }
    when 'bgs_setup'
      setup ? msg('Bigshot\'s setup window is already open.') : start_script('bigshot', ['setup'])
    when /\Abgs_p_(\d+)\z/
      name = Array(@bigshot_shown)[Regexp.last_match(1).to_i]
      bigshot_pick(name) if name
    end
  end

  # A profile picked: loaded, bigshot started again with it if it was
  # hunting (and bigshot-restart is on), or started if bigshot-start is.
  def self.bigshot_pick(name)
    hunt, setup = bigshot_scripts
    # Its window keeps its own copy of the settings and saves it on close.
    return msg('Close bigshot\'s setup window first: it saves its own settings when it closes.') if setup
    if hunt && settings['bigshot-restart'] == false
      return msg('Bigshot is hunting. Stop it, then pick the profile (or turn on restarting in SETTINGS, Bigshot).')
    end

    args = hunt ? Array(hunt.vars)[1..].to_a.compact : []
    start = hunt || settings['bigshot-start'] == true
    bigshot_job(hunt ? "Switching to #{name}" : "Loading #{name}") do
      # Read before the hunt is stopped: a profile that cannot be read leaves bigshot hunting.
      if (op = bigshot_read(name))
        bigshot_stop if hunt
        bigshot_load(name, op)
        bigshot_start(args) if start
      end
    end
  end

  # Runs the block on its own thread, the part saying what it does meanwhile.
  def self.bigshot_job(doing)
    @bigshot_busy = doing
    Thread.new do
      yield
    rescue StandardError => e
      msg("Bigshot: #{e.message}")
    ensure
      @bigshot_busy = nil
    end
  end

  # Loads a profile into bigshot's settings, as its Load Profile does.
  # @return [Boolean] whether it loaded
  # A profile's settings as bigshot keeps them, nil (and a message) when the file cannot be read.
  def self.bigshot_read(name)
    path = File.join(bigshot_dir, "#{name}.yaml")
    data = YAML.safe_load_file(path, permitted_classes: [Symbol], aliases: true)
    unless data.is_a?(Hash)
      msg("Bigshot profile #{name} could not be read.")
      return nil
    end

    op = data.transform_keys(&:to_s)
    op['profile_current'] = name
    op['save_profile_name'] = ''
    op
  rescue StandardError => e
    msg("Bigshot profile #{name} could not be read: #{e.message}")
    nil
  end

  def self.bigshot_load(name, op = bigshot_read(name))
    return false unless op

    UserVars.op = op
    @bigshot_profiles = nil
    msg("Bigshot profile #{name} loaded.")
    true
  end

  # Stops the hunting bigshot and waits for it to finish (its exit
  # handlers), no more than BIGSHOT_STOP_WAIT seconds.
  def self.bigshot_stop
    hunt, = bigshot_scripts
    return unless hunt

    hunt.kill
    hunt.join(BIGSHOT_STOP_WAIT) if hunt.respond_to?(:join)
    ends = Time.now + BIGSHOT_STOP_WAIT
    sleep 0.1 while bigshot_scripts[0] && Time.now < ends
  end

  def self.bigshot_start(args)
    hunt, = bigshot_scripts
    return msg('Bigshot is still running, so it was not started again: STOP, then HUNT.') if hunt

    started = start_script('bigshot', args)
    return started if started

    msg('Bigshot did not start. Wait a moment, then press HUNT again.')
  end
end
