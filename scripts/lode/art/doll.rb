# Which doll to draw: the character's own, a pack's or the drawn figure.

module Lode
  # One silhouette's entry: its points worked out from its own box.
  def self.silhouette(file, size, box)
    pts = SILHOUETTE_POINTS.to_h do |part, (fx, fy)|
      [part, [(box[0] + (box[2] - box[0]) * fx).round, (box[1] + (box[3] - box[1]) * fy).round]]
    end
    { file: file, size: size, box: box, points: pts }
  end

  DOLLS = {
    'custom'  => { size: DOLL_SIZE, box: DOLL_BOX, points: DOLL_POINTS },
    'male'    => silhouette('doll/male.png', [405, 816], [24, 8, 380, 802]),
    'female'  => silhouette('doll/female.png', [366, 807], [23, 23, 342, 793]),
    # The robed lich as an outline over its art faded to grey: the wounds read on it.
    'outline' => { file: 'lich/lich_doll_outline.png', size: DOLL_SIZE, box: DOLL_BOX, points: LICH_DOLL_POINTS },
    'robed'   => { file: 'lich/lich_doll_robed.png', size: DOLL_SIZE, box: DOLL_BOX, points: LICH_DOLL_POINTS }
  }.freeze
  # A doll for each race, man and woman (data/lode/dolls1/), white
  # on nothing: the window shows through where the drawing is black. Each one's
  # size and, as fractions of it, where its parts are: the head, neck, chest and
  # abdomen down its middle, then the arms, hands and legs.
  # [w, h, head, neck, chest, abdomen (y), middle (x), arms (y), right, left, hands (y), right, left, legs right, left]
  RACE_DIR = 'dolls1'
  RACE_BOXES = {
    'human_m'         => [202, 409, 0.075, 0.165, 0.255, 0.365, 0.5, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.297, 0.7],
    'human_f'         => [194, 404, 0.087, 0.177, 0.267, 0.377, 0.492, 0.382, 0.205, 0.8, 0.567, 0.09, 0.905, 0.281, 0.706],
    'giantman_m'      => [292, 474, 0.085, 0.17, 0.27, 0.375, 0.498, 0.37, 0.155, 0.845, 0.555, 0.1, 0.89, 0.303, 0.693],
    'giantman_f'      => [273, 469, 0.085, 0.17, 0.27, 0.375, 0.489, 0.37, 0.155, 0.845, 0.555, 0.1, 0.89, 0.288, 0.689],
    'half_elf_m'      => [218, 463, 0.095, 0.175, 0.265, 0.375, 0.502, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.312, 0.693],
    'half_elf_f'      => [197, 468, 0.1, 0.175, 0.265, 0.375, 0.505, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.315, 0.695],
    'elf_m'           => [197, 472, 0.075, 0.165, 0.255, 0.365, 0.492, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.279, 0.708],
    'elf_f'           => [180, 462, 0.087, 0.177, 0.267, 0.377, 0.475, 0.382, 0.205, 0.8, 0.567, 0.09, 0.905, 0.247, 0.706],
    'dark_elf_m'      => [197, 468, 0.08, 0.165, 0.255, 0.365, 0.497, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.299, 0.695],
    'dark_elf_f'      => [190, 458, 0.08, 0.165, 0.255, 0.365, 0.505, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.316, 0.695],
    'sylvankind_m'    => [198, 465, 0.075, 0.165, 0.255, 0.365, 0.492, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.28, 0.707],
    'sylvankind_f'    => [185, 485, 0.075, 0.165, 0.255, 0.365, 0.508, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.308, 0.708],
    'erithian_m'      => [190, 508, 0.085, 0.175, 0.265, 0.375, 0.503, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.3, 0.705],
    'erithian_f'      => [185, 503, 0.085, 0.175, 0.265, 0.375, 0.497, 0.37, 0.205, 0.8, 0.555, 0.09, 0.905, 0.303, 0.689],
    'aelotoi_m'       => [284, 498, 0.075, 0.165, 0.255, 0.365, 0.493, 0.37, 0.3, 0.688, 0.555, 0.21, 0.77, 0.36, 0.627],
    'aelotoi_f'       => [285, 484, 0.075, 0.165, 0.255, 0.365, 0.496, 0.37, 0.3, 0.688, 0.555, 0.21, 0.77, 0.36, 0.627],
    'half_krolvin_m'  => [239, 428, 0.13, 0.225, 0.31, 0.41, 0.492, 0.4, 0.15, 0.85, 0.565, 0.09, 0.905, 0.278, 0.705],
    'half_krolvin_f'  => [244, 417, 0.13, 0.225, 0.31, 0.41, 0.496, 0.4, 0.15, 0.85, 0.565, 0.09, 0.905, 0.299, 0.693],
    'dwarf_m'         => [328, 502, 0.1, 0.225, 0.32, 0.42, 0.5, 0.38, 0.155, 0.85, 0.545, 0.08, 0.92, 0.291, 0.707],
    'dwarf_f'         => [678, 1241, 0.1, 0.225, 0.32, 0.42, 0.487, 0.38, 0.155, 0.85, 0.545, 0.08, 0.92, 0.286, 0.688],
    'halfling_m'      => [286, 451, 0.15, 0.255, 0.35, 0.455, 0.502, 0.4, 0.205, 0.795, 0.565, 0.085, 0.91, 0.35, 0.654],
    'halfling_f'      => [293, 467, 0.15, 0.255, 0.35, 0.455, 0.498, 0.4, 0.205, 0.795, 0.565, 0.085, 0.91, 0.355, 0.642],
    'burghal_gnome_m' => [277, 513, 0.155, 0.28, 0.375, 0.475, 0.495, 0.42, 0.24, 0.755, 0.565, 0.1, 0.9, 0.325, 0.666],
    'burghal_gnome_f' => [265, 518, 0.155, 0.28, 0.375, 0.475, 0.494, 0.42, 0.24, 0.755, 0.565, 0.1, 0.9, 0.325, 0.664],
    'forest_gnome_m'  => [275, 509, 0.155, 0.28, 0.375, 0.475, 0.513, 0.42, 0.24, 0.765, 0.565, 0.1, 0.905, 0.34, 0.687],
    'forest_gnome_f'  => [264, 501, 0.155, 0.28, 0.375, 0.475, 0.504, 0.42, 0.24, 0.765, 0.565, 0.1, 0.905, 0.33, 0.678]
  }.freeze
  RACE_DOLLS = RACE_BOXES.to_h do |key, (w, h, head, neck, chest, belly, mid, ay, ar, al, hy, hr, hl, lr, ll)|
    pts = { 'head' => [mid, head], 'neck' => [mid, neck], 'chest' => [mid, chest], 'abdomen' => [mid, belly],
            'rightArm' => [ar, ay], 'leftArm' => [al, ay], 'rightHand' => [hr, hy], 'leftHand' => [hl, hy],
            'rightLeg' => [lr, 0.72], 'leftLeg' => [ll, 0.72], 'rightFoot' => [lr - 0.03, 0.965], 'leftFoot' => [ll + 0.03, 0.965] }
    [key, { file: "#{RACE_DIR}/#{key}.png", size: [w, h], box: [0, 0, w, h], race: true,
            points: pts.transform_values { |fx, fy| [(w * fx).round, (h * fy).round] } }]
  end.freeze
  DOLLS_ALL = DOLLS.merge(RACE_DOLLS).freeze
  # The races by the word the game uses, first match wins (Half-Elf before Elf).
  RACES = [[/giant/, 'giantman'], [/half.?elf/, 'half_elf'], [/dark.?elf/, 'dark_elf'], [/krolvin/, 'half_krolvin'], [/sylvan/, 'sylvankind'],
           [/erithian/, 'erithian'], [/aelotoi/, 'aelotoi'], [/dwar/, 'dwarf'], [/halfling/, 'halfling'], [/burghal/, 'burghal_gnome'],
           [/gnome/, 'forest_gnome'], [/elf|elven/, 'elf'], [/human/, 'human']].freeze
  def self.race_key(race) = RACES.find { |rx, _| race.to_s.downcase.match?(rx) }&.last || 'human'

  # True when every race's dolls are in dir (data/lode).
  def self.race_dolls?(dir) = RACE_DOLLS.values.all? { |d| File.file?(File.join(dir, d[:file])) }

  # Your own doll: the bald race doll with your hair, beard and skin from PROFILE FULL
  # (LodeLookDoll), made once into LOOKS_DIR/made and drawn in place of the race doll.
  # Its kinds are 'look:<file name>'; each has the race doll's points, moved onto its picture.
  LOOKS_DIR = 'looks1'
  def self.looks?(dir) = File.file?(File.join(dir, LOOKS_DIR, 'looks.json'))
  def self.doll_def(kind) = kind.to_s.start_with?('look:') ? (@look_defs || {}).fetch(kind) : DOLLS_ALL.fetch(kind)

  # info: 'size' and 'box' (where the doll itself is in the picture, hair around it).
  def self.look_def(doll, file, info)
    race = RACE_DOLLS.fetch(doll)
    rw, rh = race[:size]
    x1, y1, x2, y2 = info['box']
    pts = race[:points].transform_values { |px, py| [(x1 + px * (x2 - x1).to_f / rw).round, (y1 + py * (y2 - y1).to_f / rh).round] }
    { file: file, size: info['size'], box: info['box'], race: true, points: pts }
  end

  # Reads PROFILE FULL quietly and makes your doll in color and in black and white, unless the
  # same look was made before. Runs as a quiet job; nothing changes when the profile says nothing.
  def self.load_looks
    dir = @looks_dir
    return unless dir && settings['doll-looks'] != false && looks?(dir)

    race = character_race
    return unless race

    lines = Lich::Util.quiet_command_xml('profile full', %r{<output class="mono"/>}, /<prompt/)
    look = LodeLookDoll::Looks.read(lines)
    return debug('your doll: no looks in PROFILE FULL') if look.empty?

    doll = "#{race_key(race)}_#{character_gender[0]}"
    art = File.join(dir, LOOKS_DIR)
    made = File.join(art, 'made')
    FileUtils.mkdir_p(made)
    key = Zlib.crc32([LodeLookDoll::VERSION, doll, look.sort_by { |k, _| k.to_s }].inspect).to_s(16)
    kinds = {}
    { color: false, bw: true }.each do |ink, bw|
      name = "#{doll}_#{key}_#{ink}"
      png = File.join(made, "#{name}.png")
      js = File.join(made, "#{name}.json")
      info = (JSON.parse(File.read(js)) if File.file?(png) && File.file?(js)) rescue nil
      unless info
        r = LodeLookDoll.draw(art, doll, look, bw: bw)
        File.binwrite(png, r[:png])
        info = { 'size' => r[:size], 'box' => r[:box] }
        File.write(js, JSON.generate(info))
      end
      kinds[ink] = "look:#{name}"
      (@look_defs ||= {})[kinds[ink]] = look_def(doll, "#{LOOKS_DIR}/made/#{name}.png", info)
    end
    @look = { doll: doll, color: kinds[:color], bw: kinds[:bw] }
  end

  DOLL_CHOICES = %w[auto male female outline robed custom figure].freeze
  DOLL_NAMES = {
    'auto' => 'the doll that matches your character', 'male' => 'the man of your race',
    'female' => 'the woman of your race',
    'outline' => 'the lich outline (faded, the wounds easy to see)', 'robed' => 'the robed lich',
    'custom' => 'your own doll image', 'figure' => 'the drawn figure'
  }.freeze
  # The same, short, for the doll's right-click menu.
  DOLL_MENU_NAMES = {
    'auto' => 'Doll to match my character', 'male' => 'Man of my race', 'female' => 'Woman of my race',
    'outline' => 'Lich outline', 'robed' => 'Robed lich', 'custom' => 'My own doll image',
    'figure' => 'Drawn figure'
  }.freeze

  # True when both silhouettes are in dir (data/lode).
  def self.silhouettes?(dir) = %w[male.png female.png].all? { |n| File.file?(File.join(dir, 'doll', n)) }

  # Your character's gender, as Lich reads it from the game; male until it
  # knows better (INFO fills it in, and the doll is drawn long before that).
  # Asked once: Lich keeps no answer for a character whose INFO it has not
  # seen, and every such question waits on its database, so while it is still
  # unknown this asks at most once every 30 seconds, never on every render.
  GENDER_RETRY = 30

  def self.character_gender
    return @gender if @gender

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    if @gender_at.nil? || now - @gender_at >= GENDER_RETRY
      @gender_at = now
      g = begin
        Lich::Gemstone::Stats.gender.to_s.strip
      rescue StandardError
        ''
      end
      @gender = g.downcase.start_with?('f') ? 'female' : 'male' unless g.empty?
    end
    @gender || 'male'
  end

  # Your character's race, asked for the same way; nil until it is known.
  def self.character_race
    return @race if @race

    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    if @race_at.nil? || now - @race_at >= GENDER_RETRY
      @race_at = now
      r = begin
        Lich::Gemstone::Stats.race.to_s.strip
      rescue StandardError
        ''
      end
      @race = r unless r.empty?
    end
    @race
  end

  # The doll picked, as one of DOLL_CHOICES.
  def self.doll_choice(doll) = DOLL_CHOICES.include?(doll.to_s) ? doll.to_s : 'auto'

  # Whether a choice has its art here (src: the art hash made at start from
  # data/lode). The art packs are optional: a choice without its
  # art draws the figure or the drawn icons, and the menus say it is missing.
  def self.doll_available?(kind, src)
    case kind.to_s
    when 'male', 'female' then src[:dolls] || src[:race_dolls] ? true : false
    when 'outline', 'robed' then src[:lich] ? true : false
    when 'custom' then src[:doll] ? true : false
    else true
    end
  end

  # The same, read from the folder, for the settings window and the flags
  # (they can run without the suite open).
  def self.art_on_disk
    dir = File.join(DATA_DIR, 'lode')
    { lich: LichArt.installed?(dir), bw: BwArt.installed?(dir), dolls: silhouettes?(dir), race_dolls: race_dolls?(dir), doll: File.file?(custom_doll_path) }
  rescue StandardError
    {}
  end

  ART_MISSING = ' (not installed: the drawn art shows until it is added to data/lode)'.freeze

  # The custom doll's image: one of your own (--doll-file, or SETTINGS),
  # else the one the uberbar has always used.
  def self.custom_doll_path
    own = settings['doll-file'].to_s.strip
    # A .png, since it is served under that name; anything else is ignored.
    return own if !own.empty? && File.extname(own).casecmp('.png').zero? && File.file?(own)

    File.join(SCRIPT_DIR, DOLL_FILE)
  end

  # A doll image just picked: copy it in beside the rest of the art and point
  # the page at it, without a restart (the window takes it up within a minute,
  # which is how long it keeps an image).
  def self.reload_custom_doll
    dir = File.join(DATA_DIR, 'lode')
    want = custom_doll_path
    # Pointing at another file copies it in, even where that file is the same
    # size with an older date on it than the copy already here.
    if @doll_src && @doll_src != want
      File.delete(File.join(dir, DOLL_FILE)) if File.file?(File.join(dir, DOLL_FILE))
    end
    @doll_src = want
    names = Art.ensure(dir, doll: want)
    return unless names[:doll] && art.is_a?(Hash) && art[:prefix]

    self.art = art.merge(doll: art[:prefix] + names[:doll])
  rescue StandardError => e
    debug("custom doll: #{e.class}")
  end

  def self.doll_scale(kind = 'custom')
    d = doll_def(kind)
    box = d[:box]
    tall = DOLL_HEIGHT.to_f / (box[3] - box[1])
    # A broad race's doll is a little shorter, so its hands stay in the part.
    d[:race] ? [tall, DOLL_AREA_W.to_f / (box[2] - box[0])].min : tall
  end

  # Where a doll starts down: every one stands on the same line.
  def self.doll_top(kind = 'custom')
    box = doll_def(kind)[:box]
    DOLL_TOP + (DOLL_HEIGHT - (box[3] - box[1]) * doll_scale(kind)).round
  end

  # Which doll to draw ('human_m', 'outline', 'robed', 'custom'...), or nil for the
  # drawn figure. Anything else (auto and bones from before 1.28.0) is the
  # outline. A lich doll whose art is missing is the custom doll if there is
  # one, else the figure.
  def self.doll_kind(m, src)
    custom = src[:doll] ? 'custom' : nil
    lich = src[:lich] && src[:prefix]
    base = src[:dolls] && src[:prefix]
    want = m[:doll].to_s
    # Matching: the silhouette for the character's gender, the lich outline
    # where the silhouettes are not installed.
    want = (m[:gender].to_s == 'female' ? 'female' : 'male') if want == 'auto' || want.empty?
    if src[:race_dolls] && src[:prefix] && %w[male female].include?(want)
      race = "#{race_key(m[:race])}_#{want[0]}"
      look = m[:look] && m[:look][:doll] == race ? m[:look][m[:icon_color].to_s == 'bw' ? :bw : :color] : nil
      return look && (@look_defs || {}).key?(look) ? look : race
    end

    case want
    when 'figure' then nil
    when 'custom' then custom
    when 'male', 'female' then base ? want : (lich ? 'outline' : custom)
    when 'robed' then lich ? 'robed' : custom
    else lich ? 'outline' : custom
    end
  end

  # Beside a race's doll the eyes are at the part's edges, clear of ears and hair.
  RACE_EYES = { 'rightEye' => ['right eye', 7, 6], 'leftEye' => ['left eye', 87, 6] }.freeze

  def self.doll_src(kind, src) = kind == 'custom' ? src[:doll] : src[:prefix] + doll_def(kind)[:file]

  # Where a doll's figure starts across: centred in the doll part by its own
  # width (the silhouettes are narrower than the lich dolls).
  def self.doll_left(kind = 'custom')
    box = doll_def(kind)[:box]
    ((DOLL_AREA_W - (box[2] - box[0]) * doll_scale(kind)) / 2.0).round
  end

  # The doll image's layer, margin included, placed so the figure sits in the box.
  def self.doll_layer(src, kind = 'custom')
    d = doll_def(kind)
    s = doll_scale(kind)
    { kind: :image, src: src, x: (doll_left(kind) - d[:box][0] * s).round, y: (doll_top(kind) - d[:box][1] * s).round,
      w: (d[:size][0] * s).round, h: (d[:size][1] * s).round }
  end

  # BODY with the parts moved onto the doll; eyes, back and nerves stay beside it.
  def self.doll_body(kind = 'custom')
    @doll_bodies ||= {}
    @doll_bodies[kind] ||= begin
      d = doll_def(kind)
      s = doll_scale(kind)
      BODY.to_h do |area, (name, x, y)|
        fx, fy = d[:points][area]
        next [area, [name, x, y]] unless fx

        [area, [name, (doll_left(kind) + (fx - d[:box][0]) * s).round, (doll_top(kind) + (fy - d[:box][1]) * s).round]]
      end.merge('back' => ['back', 11, 116], 'nsys' => ['nerves', 81, 116], **(d[:race] ? RACE_EYES : {})).freeze
    end
  end
end
