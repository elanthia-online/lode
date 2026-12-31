# Which doll to draw: the character's own, a lich or the drawn figure.

module Lode
  DOLLS = {
    'custom'  => { size: DOLL_SIZE, box: DOLL_BOX, points: DOLL_POINTS },
    # The robed lich as an outline over its art faded to grey: the wounds read on it.
    'outline' => { pics: true, file: 'dolls/lich_doll_outline.png', size: DOLL_SIZE, box: DOLL_BOX, points: LICH_DOLL_POINTS },
    'robed'   => { pics: true, file: 'dolls/lich_doll_robed.png', size: DOLL_SIZE, box: DOLL_BOX, points: LICH_DOLL_POINTS }
  }.freeze
  # A doll for each race, man and woman (pictures/looks/bodies): bald, in tan skin and white
  # clothes. Each one's size and, as fractions of it, where its parts are.
  # [w, h, head, neck, chest, abdomen (y), middle (x), arms (y), right, left, hands (y), right, left,
  #  legs (y), right, left, feet (y), right, left]
  RACE_BOXES = {
    'aelotoi_f'       => [195, 480, 0.093, 0.163, 0.23, 0.339, 0.492, 0.35, 0.252, 0.748, 0.527, 0.101, 0.891, 0.726, 0.351, 0.659, 0.965, 0.277, 0.729],
    'aelotoi_m'       => [205, 480, 0.092, 0.165, 0.233, 0.343, 0.483, 0.354, 0.234, 0.764, 0.533, 0.106, 0.891, 0.729, 0.34, 0.651, 0.965, 0.276, 0.717],
    'burghal_gnome_f' => [257, 480, 0.123, 0.231, 0.299, 0.411, 0.507, 0.422, 0.227, 0.77, 0.603, 0.104, 0.893, 0.77, 0.343, 0.653, 0.965, 0.277, 0.721],
    'burghal_gnome_m' => [259, 480, 0.134, 0.241, 0.307, 0.416, 0.508, 0.427, 0.221, 0.778, 0.603, 0.104, 0.893, 0.77, 0.347, 0.654, 0.965, 0.278, 0.722],
    'dark_elf_f'      => [206, 480, 0.083, 0.151, 0.223, 0.341, 0.503, 0.353, 0.238, 0.762, 0.545, 0.094, 0.905, 0.736, 0.345, 0.665, 0.965, 0.265, 0.752],
    'dark_elf_m'      => [220, 480, 0.086, 0.151, 0.222, 0.34, 0.502, 0.351, 0.227, 0.769, 0.541, 0.098, 0.898, 0.734, 0.331, 0.658, 0.965, 0.238, 0.746],
    'dwarf_f'         => [304, 480, 0.095, 0.189, 0.261, 0.381, 0.503, 0.393, 0.22, 0.769, 0.587, 0.108, 0.894, 0.76, 0.333, 0.667, 0.965, 0.27, 0.727],
    'dwarf_m'         => [335, 480, 0.098, 0.189, 0.262, 0.383, 0.502, 0.395, 0.207, 0.791, 0.589, 0.106, 0.891, 0.762, 0.342, 0.659, 0.965, 0.286, 0.717],
    'elf_f'           => [199, 480, 0.076, 0.142, 0.213, 0.331, 0.496, 0.343, 0.232, 0.763, 0.534, 0.097, 0.899, 0.73, 0.33, 0.659, 0.965, 0.231, 0.755],
    'elf_m'           => [208, 480, 0.077, 0.143, 0.215, 0.334, 0.501, 0.346, 0.223, 0.78, 0.539, 0.099, 0.899, 0.733, 0.345, 0.661, 0.965, 0.246, 0.759],
    'erithian_f'      => [188, 480, 0.084, 0.149, 0.222, 0.342, 0.496, 0.354, 0.242, 0.752, 0.547, 0.094, 0.906, 0.737, 0.351, 0.652, 0.965, 0.286, 0.718],
    'erithian_m'      => [190, 480, 0.084, 0.147, 0.22, 0.34, 0.501, 0.352, 0.226, 0.772, 0.545, 0.099, 0.898, 0.736, 0.338, 0.659, 0.965, 0.269, 0.726],
    'forest_gnome_f'  => [280, 480, 0.116, 0.231, 0.3, 0.414, 0.504, 0.426, 0.214, 0.778, 0.61, 0.102, 0.893, 0.774, 0.345, 0.647, 0.965, 0.262, 0.727],
    'forest_gnome_m'  => [284, 480, 0.116, 0.238, 0.306, 0.418, 0.499, 0.429, 0.2, 0.796, 0.61, 0.103, 0.894, 0.774, 0.349, 0.648, 0.965, 0.265, 0.727],
    'giantman_f'      => [285, 480, 0.069, 0.132, 0.212, 0.342, 0.5, 0.355, 0.191, 0.81, 0.566, 0.095, 0.902, 0.748, 0.316, 0.672, 0.965, 0.234, 0.757],
    'giantman_m'      => [302, 480, 0.069, 0.13, 0.21, 0.342, 0.509, 0.355, 0.169, 0.838, 0.569, 0.099, 0.902, 0.75, 0.332, 0.667, 0.965, 0.256, 0.741],
    'half_elf_f'      => [216, 480, 0.083, 0.148, 0.219, 0.336, 0.502, 0.348, 0.223, 0.778, 0.536, 0.092, 0.91, 0.731, 0.343, 0.66, 0.965, 0.276, 0.726],
    'half_elf_m'      => [231, 480, 0.081, 0.148, 0.22, 0.339, 0.498, 0.351, 0.211, 0.786, 0.544, 0.092, 0.904, 0.735, 0.33, 0.658, 0.965, 0.262, 0.732],
    'half_krolvin_f'  => [256, 480, 0.084, 0.158, 0.229, 0.347, 0.503, 0.359, 0.204, 0.793, 0.549, 0.097, 0.898, 0.739, 0.329, 0.67, 0.965, 0.242, 0.756],
    'half_krolvin_m'  => [272, 480, 0.083, 0.156, 0.229, 0.35, 0.507, 0.362, 0.174, 0.825, 0.557, 0.1, 0.899, 0.743, 0.332, 0.67, 0.965, 0.256, 0.741],
    'halfling_f'      => [315, 480, 0.115, 0.218, 0.287, 0.401, 0.499, 0.413, 0.218, 0.787, 0.597, 0.092, 0.909, 0.766, 0.367, 0.638, 0.965, 0.308, 0.693],
    'halfling_m'      => [323, 480, 0.115, 0.23, 0.297, 0.407, 0.506, 0.418, 0.192, 0.812, 0.596, 0.092, 0.908, 0.766, 0.362, 0.636, 0.965, 0.298, 0.699],
    'human_f'         => [232, 480, 0.08, 0.15, 0.222, 0.34, 0.502, 0.351, 0.226, 0.774, 0.542, 0.095, 0.905, 0.734, 0.346, 0.65, 0.965, 0.264, 0.737],
    'human_m'         => [239, 480, 0.079, 0.145, 0.218, 0.339, 0.503, 0.351, 0.217, 0.783, 0.546, 0.098, 0.904, 0.736, 0.339, 0.658, 0.965, 0.261, 0.732],
    'sylvankind_f'    => [196, 480, 0.079, 0.146, 0.218, 0.336, 0.504, 0.348, 0.24, 0.757, 0.54, 0.098, 0.899, 0.733, 0.338, 0.663, 0.965, 0.269, 0.728],
    'sylvankind_m'    => [210, 480, 0.082, 0.148, 0.22, 0.339, 0.495, 0.35, 0.21, 0.785, 0.543, 0.101, 0.895, 0.735, 0.327, 0.663, 0.965, 0.259, 0.73]
  }.freeze
  RACE_DOLLS = RACE_BOXES.to_h do |key, (w, h, head, neck, chest, belly, mid, ay, ar, al, hy, hr, hl, ly, lr, ll, fy, fr, fl)|
    pts = { 'head' => [mid, head], 'neck' => [mid, neck], 'chest' => [mid, chest], 'abdomen' => [mid, belly],
            'rightArm' => [ar, ay], 'leftArm' => [al, ay], 'rightHand' => [hr, hy], 'leftHand' => [hl, hy],
            'rightLeg' => [lr, ly], 'leftLeg' => [ll, ly], 'rightFoot' => [fr, fy], 'leftFoot' => [fl, fy] }
    [key, { pics: true, file: "looks/bodies/#{key}.png", size: [w, h], box: [0, 0, w, h], race: true,
            points: pts.transform_values { |fx, fy| [(w * fx).round, (h * fy).round] } }]
  end.freeze
  DOLLS_ALL = DOLLS.merge(RACE_DOLLS).freeze
  # The races by the word the game uses, first match wins (Half-Elf before Elf).
  RACES = [[/giant/, 'giantman'], [/half.?elf/, 'half_elf'], [/dark.?elf/, 'dark_elf'], [/krolvin/, 'half_krolvin'], [/sylvan/, 'sylvankind'],
           [/erithian/, 'erithian'], [/aelotoi/, 'aelotoi'], [/dwar/, 'dwarf'], [/halfling/, 'halfling'], [/burghal/, 'burghal_gnome'],
           [/gnome/, 'forest_gnome'], [/elf|elven/, 'elf'], [/human/, 'human']].freeze
  def self.race_key(race) = RACES.find { |rx, _| race.to_s.downcase.match?(rx) }&.last || 'human'

  # The race dolls as they are shown (LodeLookDoll): yours with your hair, beard and skin from
  # PROFILE FULL, and both in the clothes color picked. Made once into MADE_DIR (data/lode) and
  # drawn in place of the plain body. Their kinds are 'look:<file name>'; each has the race
  # doll's points, moved onto its picture.
  LOOKS_ART = File.expand_path('../pictures/looks', __dir__)
  MADE_DIR = 'looks2'
  MADE_KEPT = 200 # pictures; the ones unused the longest go first
  def self.race_dolls? = File.file?(File.join(LOOKS_ART, 'looks.json'))
  def self.doll_def(kind) = kind.to_s.start_with?('look:') ? (@look_defs || {}).fetch(kind) : DOLLS_ALL.fetch(kind)

  # info: 'size' and 'box' (where the doll itself is in the picture, hair around it).
  def self.look_def(doll, file, info)
    race = RACE_DOLLS.fetch(doll)
    rw, rh = race[:size]
    x1, y1, x2, y2 = info['box']
    pts = race[:points].transform_values { |px, py| [(x1 + px * (x2 - x1).to_f / rw).round, (y1 + py * (y2 - y1).to_f / rh).round] }
    { file: file, size: info['size'], box: info['box'], top: info['top'], race: true, points: pts }
  end

  # The race dolls' clothes, #rrggbb, or nil for white: from the doll's text style, so the open
  # Text Style shows each color as it is picked.
  def self.doll_clothes = style_view.dig('doll', 'clothes').to_s[/\A#\h{6}\z/]

  # Whether the dolls have to be drawn again: asked for, in clothes of another color, or your
  # gender is known since. Lich can learn your race and gender after LODE starts: it waits for the race.
  def self.looks_due?
    return false unless character_race

    @looks_wanted || (@looks_dir ? doll_clothes != @looks_clothes || character_gender != @looks_gender : false)
  end

  # Makes the man and the woman of your race, in color and in grayscale. Yours has the hair, beard
  # and skin PROFILE FULL tells of (read quietly, once), unless its menu says not to. A quiet job.
  def self.load_looks
    dir = @looks_dir
    @looks_clothes = clothes = doll_clothes
    @looks_gender = character_gender
    race = character_race
    return unless dir && race && race_dolls?

    look = {}
    if settings['doll-looks'] != false
      @looks_read = LodeLookDoll::Looks.read(Lich::Util.quiet_command_xml('profile full', %r{<output class="mono"/>}, /<prompt/)) if @looks_read.nil? || @looks_read.empty?
      debug('your doll: no looks in PROFILE FULL') if @looks_read.empty?
      look = @looks_read
    end
    @look = %w[m f].to_h do |g|
      doll = "#{race_key(race)}_#{g}"
      [doll, make_look(dir, doll, g == character_gender[0] ? look : {}, clothes)]
    end
    trim_looks(dir)
  end

  # @return [Hash] the kinds to draw this doll as, { color:, bw: }, made now unless they were before
  def self.make_look(dir, doll, look, clothes)
    made = File.join(dir, MADE_DIR)
    FileUtils.mkdir_p(made)
    key = Zlib.crc32([LodeLookDoll::VERSION, doll, look.sort_by { |k, _| k.to_s }, clothes].inspect).to_s(16)
    { color: false, bw: true }.to_h do |ink, bw|
      name = "#{doll}_#{key}_#{ink}"
      png = File.join(made, "#{name}.png")
      js = File.join(made, "#{name}.json")
      info = (JSON.parse(File.read(js)) if File.file?(png) && File.file?(js)) rescue nil
      if info
        FileUtils.touch(png)
      else
        r = LodeLookDoll.draw(LOOKS_ART, doll, look, bw: bw, clothes: clothes&.then { |c| c[1..].scan(/../).map(&:hex) })
        Art.place(png, r[:png])
        info = { 'size' => r[:size], 'box' => r[:box], 'top' => r[:top] }
        Art.place(js, JSON.generate(info))
      end
      (@look_defs ||= {})["look:#{name}"] = look_def(doll, "#{MADE_DIR}/#{name}.png", info)
      [ink, "look:#{name}"]
    end
  end

  def self.trim_looks(dir)
    pngs = Dir.glob(File.join(dir, MADE_DIR, '*.png')).sort_by { |f| File.mtime(f) }
    pngs.first([pngs.size - MADE_KEPT, 0].max).each { |f| FileUtils.rm_f([f, f.sub(/png\z/, 'json')]) }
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

  # Whether a choice has its art here (src: the art hash made at start). A
  # choice without it draws another doll or the figure, and the menus say so.
  def self.doll_available?(kind, src)
    case kind.to_s
    when 'male', 'female' then src[:race_dolls] ? true : false
    when 'custom' then src[:doll] ? true : false
    else true
    end
  end

  # The same, read from the folder, for the settings window and the flags
  # (they can run without the suite open).
  def self.art_on_disk
    { race_dolls: race_dolls?, doll: File.file?(custom_doll_path) }
  rescue StandardError
    {}
  end

  ART_MISSING = ' (its picture is missing, so another doll shows)'.freeze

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
    # High hair makes its doll a little smaller, so all of it shows.
    tall = [tall, (DOLL_HEIGHT + DOLL_TOP - 1).to_f / (box[3] - d[:top])].min if d[:top]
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
  # outline.
  def self.doll_kind(m, src)
    custom = src[:doll] ? 'custom' : nil
    lich = src[:pics]
    want = m[:doll].to_s
    # Matching: the race's doll for the character's gender, the lich outline
    # where those could not be drawn.
    want = (m[:gender].to_s == 'female' ? 'female' : 'male') if want == 'auto' || want.empty?
    if src[:race_dolls] && src[:prefix] && %w[male female].include?(want)
      race = "#{race_key(m[:race])}_#{want[0]}"
      look = (m[:look] || {}).dig(race, m[:icon_color].to_s == 'bw' ? :bw : :color)
      return look && (@look_defs || {}).key?(look) ? look : race
    end

    case want
    when 'figure' then nil
    when 'custom' then custom
    when 'male', 'female' then lich ? 'outline' : custom
    when 'robed' then lich ? 'robed' : custom
    else lich ? 'outline' : custom
    end
  end

  # Beside a race's doll the eyes are at the part's edges, clear of ears and hair.
  RACE_EYES = { 'rightEye' => ['right eye', 7, 6], 'leftEye' => ['left eye', 87, 6] }.freeze

  def self.doll_src(kind, src)
    return src[:doll] if kind == 'custom'

    d = doll_def(kind)
    (d[:pics] ? src[:pics] : src[:prefix]) + d[:file]
  end

  # Where a doll's figure starts across: centred in the doll part by its own
  # width (most races' are narrower than the lich dolls).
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
      end.then do |body|
        low = d[:race] ? [116, body['rightHand'][2] + 22, body['leftHand'][2] + 22].max : 116 # clear of a broad race's hands
        body.merge('back' => ['back', 11, low], 'nsys' => ['nerves', 81, low], **(d[:race] ? RACE_EYES : {}))
      end.freeze
    end
  end
end
