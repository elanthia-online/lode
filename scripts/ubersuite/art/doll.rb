# Which doll to draw: the character's own, a pack's or the drawn figure.

module UberSuiteWebUI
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
  DOLL_CHOICES = %w[auto male female outline robed custom figure].freeze
  DOLL_NAMES = {
    'auto' => 'the silhouette that matches your character', 'male' => 'the male silhouette',
    'female' => 'the female silhouette',
    'outline' => 'the lich outline (faded, the wounds easy to see)', 'robed' => 'the robed lich',
    'custom' => 'your own doll image', 'figure' => 'the drawn figure'
  }.freeze
  # The same, short, for the doll's right-click menu.
  DOLL_MENU_NAMES = {
    'auto' => 'Doll to match my character', 'male' => 'Male silhouette', 'female' => 'Female silhouette',
    'outline' => 'Lich outline', 'robed' => 'Robed lich', 'custom' => 'My own doll image',
    'figure' => 'Drawn figure'
  }.freeze

  # True when both silhouettes are in dir (data/ubersuite_webui).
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

  # The doll picked, as one of DOLL_CHOICES.
  def self.doll_choice(doll) = DOLL_CHOICES.include?(doll.to_s) ? doll.to_s : 'auto'

  # Whether a choice has its art here (src: the art hash made at start from
  # data/ubersuite_webui). The art packs are optional: a choice without its
  # art draws the figure or the drawn icons, and the menus say it is missing.
  def self.doll_available?(kind, src)
    case kind.to_s
    when 'male', 'female' then src[:dolls] ? true : false
    when 'outline', 'robed' then src[:lich] ? true : false
    when 'custom' then src[:doll] ? true : false
    else true
    end
  end

  def self.icon_art_available?(name, src) = name.to_s == 'drawn' || (src[name.to_s.to_sym] ? true : false)

  # The same, read from the folder, for the settings window and the flags
  # (they can run without the suite open).
  def self.art_on_disk
    dir = File.join(DATA_DIR, 'ubersuite_webui')
    { neon: NeonArt.installed?(dir), lich: LichArt.installed?(dir), dolls: silhouettes?(dir), doll: File.file?(custom_doll_path) }
  rescue StandardError
    {}
  end

  ART_MISSING = ' (not installed: the drawn art shows until it is added to data/ubersuite_webui)'.freeze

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
    dir = File.join(DATA_DIR, 'ubersuite_webui')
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
    box = DOLLS.fetch(kind)[:box]
    DOLL_HEIGHT.to_f / (box[3] - box[1])
  end

  # Which doll to draw ('outline', 'robed' or 'custom'), or nil for the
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
    case want
    when 'figure' then nil
    when 'custom' then custom
    when 'male', 'female' then base ? want : (lich ? 'outline' : custom)
    when 'robed' then lich ? 'robed' : custom
    else lich ? 'outline' : custom
    end
  end

  def self.doll_src(kind, src) = kind == 'custom' ? src[:doll] : src[:prefix] + DOLLS.fetch(kind)[:file]

  # Where a doll's figure starts across: centred in the doll part by its own
  # width (the silhouettes are narrower than the lich dolls).
  def self.doll_left(kind = 'custom')
    box = DOLLS.fetch(kind)[:box]
    ((DOLL_AREA_W - (box[2] - box[0]) * doll_scale(kind)) / 2.0).round
  end

  # The doll image's layer, margin included, placed so the figure sits in the box.
  def self.doll_layer(src, kind = 'custom')
    d = DOLLS.fetch(kind)
    s = doll_scale(kind)
    { kind: :image, src: src, x: (doll_left(kind) - d[:box][0] * s).round, y: (DOLL_TOP - d[:box][1] * s).round,
      w: (d[:size][0] * s).round, h: (d[:size][1] * s).round }
  end

  # BODY with the parts moved onto the doll; eyes, back and nerves stay beside it.
  def self.doll_body(kind = 'custom')
    @doll_bodies ||= {}
    @doll_bodies[kind] ||= begin
      d = DOLLS.fetch(kind)
      s = doll_scale(kind)
      BODY.to_h do |area, (name, x, y)|
        fx, fy = d[:points][area]
        next [area, [name, x, y]] unless fx

        [area, [name, (doll_left(kind) + (fx - d[:box][0]) * s).round, (DOLL_TOP + (fy - d[:box][1]) * s).round]]
      end.merge('back' => ['back', 11, 116], 'nsys' => ['nerves', 81, 116]).freeze
    end
  end
end
