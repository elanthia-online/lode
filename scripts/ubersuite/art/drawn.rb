# The art the suite draws for itself, and colour helpers.

module UberSuiteWebUI
  def self.rgb(r, g, b, a = 1.0) = { r: r, g: g, b: b, a: a }

  # Palette sampled from Saga's player panel.
  BG      = rgb(27, 33, 45)
  TRACK   = rgb(41, 49, 64)

  # The BG button's palette: Saga navy first, then other dark backgrounds.
  BACKGROUNDS = %w[#1b212d #000000 #202024 #28303c #101830 #0e282c #14241a #28182c #301216 #2c2018].freeze

  # '#rrggbb' => rgb, or nil when it is not a color.
  def self.hex_rgb(hex)
    return unless hex.to_s =~ /\A#?(\h{2})(\h{2})(\h{2})\z/

    rgb(Regexp.last_match(1).hex, Regexp.last_match(2).hex, Regexp.last_match(3).hex)
  end

  # Empty bar tracks are the background lifted a little, as Saga's are.
  def self.track_for(bg) = rgb(*[bg[:r] + 14, bg[:g] + 16, bg[:b] + 19].map { |c| c.clamp(0, 255) })

  def self.track = Thread.current[:uberbar_track] || TRACK
  CAPTION = rgb(150, 158, 172)
  VALUE   = rgb(234, 236, 242)
  DARK    = rgb(38, 40, 50)
  # The system the suite runs on: :windows, :mac or :linux (any other Unix).
  OS_KIND = if RUBY_PLATFORM =~ /mingw|mswin|cygwin/i then :windows
            elsif RUBY_PLATFORM.include?('darwin') then :mac
            else :linux
            end
  # A highlight sound's file, as the system writes one (the sound box's hint).
  SOUND_EXAMPLE = (OS_KIND == :windows ? 'C:\\sounds\\ding.wav' : '~/sounds/ding.wav').freeze
  # Saga's font, then each system's own fixed-width font when it lacks it:
  # Consolas (Windows), Menlo (Mac), DejaVu Sans Mono (most Linux).
  FONT = 'Fira Code, Consolas, Menlo, DejaVu Sans Mono, Liberation Mono, monospace'.freeze

  # Gradient name => [left color, right color, text color].
  GRADIENTS = {
    health: [[196, 72, 83], [226, 90, 58], :light],
    mana: [[78, 73, 216], [58, 127, 217], :light],
    stamina: [[204, 95, 26], [224, 154, 30], :light],
    spirit: [[233, 218, 195], [214, 221, 230], :dark],
    gold: [[191, 143, 64], [220, 202, 80], :light],
    mind: [[46, 122, 118], [84, 168, 148], :light],
    stance: [[66, 88, 146], [98, 126, 192], :light],
    burden: [[160, 104, 44], [214, 150, 58], :light],
    atp: [[120, 88, 210], [105, 150, 246], :light],
    essence: [[112, 62, 164], [166, 94, 206], :light]
  }.freeze

  # Badge tint by injury kind; the rank is printed on the badge.
  BADGE = {
    wound: rgb(251, 160, 96),
    scar: rgb(160, 168, 180),
    nerve: rgb(105, 150, 246)
  }.freeze

  # Draws the figure, eyes, badge and bar pieces as PNGs. Original art in the
  # style of Saga's player panel, made from signed distances so it needs no gems.
  module Art
    VERSION = 3
    SS = 3 # pixels per dialog pixel
    FIG_W = 90
    FIG_H = 126
    RADIUS = 3
    CAP_HEIGHTS = [13, 9, 6].freeze

    def self.files
      f = { figure: "figure_v#{VERSION}.png", dot: "dot_v#{VERSION}.png", eye: "eye_v#{VERSION}.png" }
      CAP_HEIGHTS.each do |h|
        f[:"cap_l_#{h}"] = "cap_l_#{h}_v#{VERSION}.png"
        f[:"cap_r_#{h}"] = "cap_r_#{h}_v#{VERSION}.png"
      end
      GRADIENTS.each_key { |g| f[:"grad_#{g}"] = "grad_#{g}_v#{VERSION}.png" }
      f
    end

    # Writes any missing art into dir and returns the file names. A doll
    # image, when given and present, is copied in beside them.
    def self.ensure(dir, doll: nil)
      require 'fileutils'
      FileUtils.mkdir_p(dir)
      names = files
      names.each do |key, name|
        path = File.join(dir, name)
        next if File.exist?(path)

        case key.to_s
        when 'figure' then png(path, FIG_W * SS, FIG_H * SS) { |x, y| figure_px((x + 0.5) / SS, (y + 0.5) / SS) }
        when 'dot' then png(path, 30, 30) { |x, y| dot_px(x, y) }
        when 'eye' then png(path, 14 * SS, 8 * SS) { |x, y| eye_px((x + 0.5) / SS, (y + 0.5) / SS) }
        when /\Acap_([lr])_(\d+)\z/
          side = Regexp.last_match(1)
          h = Regexp.last_match(2).to_i
          r = [RADIUS, h / 2.0].min
          png(path, (r * SS).ceil, h * SS) { |x, y| cap_px((x + 0.5) / SS, (y + 0.5) / SS, r, h, side) }
        when /\Agrad_(\w+)\z/
          from, to, = GRADIENTS.fetch(Regexp.last_match(1).to_sym)
          png(path, 64, 2) { |x, _y| from.zip(to).map { |a, b| a + (b - a) * x / 63.0 }.map(&:round) + [255] }
        end
      end
      if doll && File.file?(doll)
        copy = File.join(dir, UberSuiteWebUI::DOLL_FILE)
        fresh = File.exist?(copy) && File.size(copy) == File.size(doll) && File.mtime(copy) >= File.mtime(doll)
        FileUtils.cp(doll, copy) unless fresh
        names[:doll] = UberSuiteWebUI::DOLL_FILE
      end
      names
    end

    def self.png(path, w, h)
      raw = String.new(capacity: (w * 4 + 1) * h, encoding: Encoding::BINARY)
      h.times do |y|
        raw << "\x00".b
        w.times { |x| raw << yield(x, y).pack('C4') }
      end
      chunk = ->(t, d) { [d.bytesize].pack('N') + t + d + [Zlib.crc32(t + d)].pack('N') }
      data = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A].pack('C*') + chunk.('IHDR', [w, h, 8, 6, 0, 0, 0].pack('NNCCCCC')) +
             chunk.('IDAT', Zlib::Deflate.deflate(raw, 9)) + chunk.('IEND', ''.b)
      tmp = "#{path}.tmp"
      File.binwrite(tmp, data)
      File.rename(tmp, path)
    end

    def self.capsule(px, py, ax, ay, bx, by, r)
      pax = px - ax
      pay = py - ay
      bax = bx - ax
      bay = by - ay
      t = ((pax * bax + pay * bay) / (bax * bax + bay * bay)).clamp(0.0, 1.0)
      Math.hypot(pax - bax * t, pay - bay * t) - r
    end

    def self.ellipse(px, py, cx, cy, rx, ry)
      (Math.hypot((px - cx) / rx, (py - cy) / ry) - 1.0) * [rx, ry].min
    end

    def self.polygon(px, py, pts)
      d = Float::INFINITY
      inside = false
      pts.each_with_index do |(ax, ay), i|
        bx, by = pts[(i + 1) % pts.size]
        d = [d, capsule(px, py, ax, ay, bx, by, 0.0)].min
        inside = !inside if (ay > py) != (by > py) && px < (bx - ax) * (py - ay) / (by - ay) + ax
      end
      inside ? -d : d
    end

    def self.smin(a, b, k)
      h = (0.5 + 0.5 * (b - a) / k).clamp(0.0, 1.0)
      b * (1 - h) + a * h - k * h * (1 - h)
    end

    TORSO = [[30.5, 31], [59.5, 31], [55.5, 57], [57.5, 72], [32.5, 72], [34.5, 57]].freeze

    def self.body(x, y)
      parts = [
        ellipse(x, y, 45, 13.5, 7, 8.6),
        capsule(x, y, 45, 20, 45, 28, 3.7),
        polygon(x, y, TORSO),
        capsule(x, y, 37, 32.5, 53, 32.5, 5.2),
        capsule(x, y, 33, 33, 28, 56, 4.9),
        capsule(x, y, 57, 33, 62, 56, 4.9),
        capsule(x, y, 28, 56, 25, 75, 4.0),
        capsule(x, y, 62, 56, 65, 75, 4.0),
        ellipse(x, y, 25, 80, 3.3, 4.8),
        ellipse(x, y, 65, 80, 3.3, 4.8),
        capsule(x, y, 39.5, 70, 37.5, 97, 6.6),
        capsule(x, y, 50.5, 70, 52.5, 97, 6.6),
        capsule(x, y, 37.5, 97, 35.5, 116, 4.9),
        capsule(x, y, 52.5, 97, 54.5, 116, 4.9),
        ellipse(x, y, 34, 120.5, 4.6, 2.7),
        ellipse(x, y, 56, 120.5, 4.6, 2.7)
      ]
      parts.reduce { |a, b| smin(a, b, 1.6) }
    end

    # One pixel of the figure: flat sea green with a soft shaded rim.
    def self.figure_px(x, y)
      d = body(45 + (x - 45) / 1.1, y)
      a = (0.5 - d * SS).clamp(0.0, 1.0) # one screen pixel of antialiasing
      shade = 1.0 - 0.16 * Math.exp(d / 1.6) # darker near the edge
      px = [170 * shade, 205 * shade, 192 * shade, a * 255]
      px.map { |c| c.round.clamp(0, 255) }
    end

    def self.over(dst, rgb, a)
      return dst if a <= 0

      da = dst[3] / 255.0
      oa = a + da * (1 - a)
      return [0, 0, 0, 0] if oa <= 0

      col = (0..2).map { |i| (rgb[i] * a + dst[i] * da * (1 - a)) / oa }
      col + [oa * 255]
    end

    # A grey line-art eye, like Saga's eye icons.
    def self.eye(px, x, y, cx, cy)
      e = ellipse(x, y, cx, cy, 6.0, 3.0)
      return px if e > 1.2

      line = 0.55
      px = over(px, [112, 116, 124], (1.0 - (e.abs - line / 2) * SS).clamp(0.0, 1.0))
      iris = Math.hypot(x - cx, y - cy)
      over(px, [112, 116, 124], (1.0 - (iris - 1.7) * SS).clamp(0.0, 1.0) * (e < 0 ? 1 : 0))
    end

    def self.eye_px(x, y)
      eye([0, 0, 0, 0], x, y, 7, 4).map { |c| c.round.clamp(0, 255) }
    end

    # A white disc; the bar tints it for injury badges.
    def self.dot_px(x, y)
      r = Math.hypot(x - 14.5, y - 14.5)
      a = (14.5 - r).clamp(0.0, 1.0)
      [255, 255, 255, (a * 255).round]
    end

    # The rounded end of a bar, white so a tint colors it.
    def self.cap_px(x, y, r, h, side)
      cx = side == 'l' ? r : 0.0
      cy = y.clamp(r, h - r)
      dx = side == 'l' ? [cx - x, 0].max : [x - cx, 0].max
      d = Math.hypot(dx, y - cy) - r
      [255, 255, 255, ((0.5 - d * SS).clamp(0.0, 1.0) * 255).round]
    end
  end

  # The suite's icons: a shaded, rimmed medallion with a white glyph on it,
  # drawn from signed distances into small PNGs. Glyphs live in a 32 unit
  # box. Each icon is "glyph.color" and is drawn the first time it is used.
  module Icons
    require 'fileutils'
    VERSION = 1
    PX = 60
    U = PX / 32.0 # image pixels per glyph unit
    RING_PX = 66
    RING_STEPS = 24

    COLORS = {
      debuff: [178, 48, 66], posture: [88, 100, 124], buff: [30, 138, 108], spell: [52, 94, 196],
      cooldown: [192, 128, 28], hidden: [104, 66, 160], armor: [104, 122, 146],
      warrior: [176, 60, 52], rogue: [84, 84, 104], wizard: [58, 86, 206], cleric: [196, 160, 64],
      empath: [198, 72, 126], sorcerer: [116, 56, 168], ranger: [52, 132, 66], bard: [206, 116, 36],
      monk: [168, 116, 64], paladin: [78, 132, 186], unknown: [70, 78, 96],
      stun: [204, 162, 32], dead: [62, 64, 74], sleep: [72, 70, 170], web: [112, 116, 126],
      prone: [128, 92, 60], frozen: [70, 150, 200], calm: [40, 150, 150], held: [110, 90, 130],
      creature: [150, 70, 52], hazard: [212, 140, 26], alien: [60, 160, 84], saucer: [96, 120, 200],
      gem: [44, 140, 186], treasure: [186, 142, 40], codex: [132, 86, 52]
    }.freeze

    def self.star(cx, cy, n, outer, inner, rot = 0)
      (0...(2 * n)).map do |i|
        r = i.even? ? outer : inner
        t = (rot + i * 180.0 / n) * Math::PI / 180
        [cx + r * Math.sin(t), cy - r * Math.cos(t)]
      end
    end

    def self.spiral(cx, cy, turns, r0, r1, steps)
      (0..steps).map do |i|
        f = i.to_f / steps
        t = f * turns * 2 * Math::PI
        r = r0 + (r1 - r0) * f
        [cx + r * Math.sin(t), cy - r * Math.cos(t)]
      end
    end

    def self.flake
      g = []
      6.times do |i|
        t = i * Math::PI / 3
        at = ->(r) { [16 + r * Math.sin(t), 16 - r * Math.cos(t)] }
        g << [:+, :l, 16, 16, *at.(11), 1.9]
        px, py = at.(7.2)
        [-1, 1].each do |side|
          a = t + side * Math::PI / 4
          g << [:+, :l, px, py, px + 3.4 * Math.sin(a), py - 3.4 * Math.cos(a), 1.5]
        end
      end
      g << [:+, :c, 16, 16, 2.2]
    end

    SHIELD = [[16, 5], [25.5, 8.5], [24.5, 17], [16, 27], [7.5, 17], [6.5, 8.5]].freeze
    SLASH = [[:-, :l, 6.5, 25.5, 25.5, 6.5, 4.6], [:+, :l, 7, 25, 25, 7, 2.2]].freeze

    GLYPHS = {
      swords: [[:+, :l, 9, 23, 23.5, 8.5, 2.6], [:+, :l, 23, 23, 8.5, 8.5, 2.6],
               [:+, :l, 9.4, 18.2, 13.8, 22.6, 2.2], [:+, :l, 22.6, 18.2, 18.2, 22.6, 2.2],
               [:+, :c, 7.6, 24.4, 1.9], [:+, :c, 24.4, 24.4, 1.9]],
      dagger: [[:+, :p, [[16, 4.5], [18.8, 9.5], [18.4, 19], [13.6, 19], [13.2, 9.5]]], [:-, :l, 16, 8, 16, 17, 0.8],
               [:+, :l, 10, 19.8, 22, 19.8, 2.4], [:+, :l, 16, 21, 16, 25.5, 2.8], [:+, :c, 16, 27, 2.1]],
      wand: [[:+, :p, star(19.5, 11.5, 5, 7, 3)], [:+, :l, 6.5, 26.5, 15.5, 16.5, 2.6], [:+, :c, 8.5, 10, 1.2],
             [:+, :c, 25.5, 21.5, 1.1], [:+, :c, 12.5, 6.5, 0.8]],
      cross: [[:+, :l, 16, 5, 16, 27, 3.6], [:+, :l, 8.5, 12.5, 23.5, 12.5, 3.6], [:+, :ring, 16, 12.5, 5.6, 1.6]],
      heart: [[:+, :c, 11.6, 12.6, 5], [:+, :c, 20.4, 12.6, 5], [:+, :p, [[7, 15], [25, 15], [16, 26]]]],
      mend: [[:+, :c, 11.6, 12.6, 5], [:+, :c, 20.4, 12.6, 5], [:+, :p, [[7, 15], [25, 15], [16, 26]]],
             [:-, :l, 16, 10.5, 16, 19, 1.8], [:-, :l, 11.8, 14.8, 20.2, 14.8, 1.8]],
      orb: [[:+, :c, 16, 13.5, 7.8], [:-, :e, 12.8, 10.6, 1.6, 2.6, 40],
            [:+, :p, [[10, 24.5], [22, 24.5], [19.5, 20.2], [12.5, 20.2]]], [:+, :l, 9, 26.2, 23, 26.2, 2]],
      bow: [[:+, :arc, 21, 16, 10, 2.4, 215, 325], [:+, :l, 15.3, 7.8, 15.3, 24.2, 1], [:+, :l, 7.5, 16, 24, 16, 1.6],
            [:+, :p, [[27.5, 16], [23, 12.8], [23, 19.2]]], [:+, :l, 8.5, 16, 6, 13, 1.3], [:+, :l, 8.5, 16, 6, 19, 1.3]],
      note: [[:+, :e, 12, 22.5, 4.4, 3.2, -25], [:+, :l, 15.6, 22, 15.6, 6.5, 2.1],
             [:+, :p, [[14.6, 5.5], [23.5, 9.5], [23.5, 14], [16.5, 10.6]]]],
      lotus: [[:+, :e, 16, 14.5, 3.2, 7.5, 0], [:+, :e, 10.8, 17, 2.8, 6.6, -38], [:+, :e, 21.2, 17, 2.8, 6.6, 38],
              [:+, :e, 7.6, 21, 2.2, 5, -68], [:+, :e, 24.4, 21, 2.2, 5, 68], [:+, :l, 8, 25.5, 24, 25.5, 1.8]],
      crest: [[:+, :p, SHIELD], [:-, :l, 16, 9.5, 16, 22.5, 2], [:-, :l, 10.5, 13.5, 21.5, 13.5, 2]],
      shield: [[:+, :p, SHIELD], [:-, :pl, [[10.5, 12.5], [16, 17.5], [21.5, 12.5]], 2]],
      person: [[:+, :c, 16, 11, 4.6], [:+, :e, 16, 25, 8.5, 7.5, 0], [:&, :box, 16, 15, 12, 11.5, 0]],
      bolt: [[:+, :p, [[19, 4], [8.5, 18], [15, 18], [12.5, 28], [23.5, 13], [17, 13], [20.5, 4]]]],
      skull: [[:+, :c, 16, 13.5, 9], [:+, :box, 16, 22, 5.2, 3.6, 1.2], [:-, :e, 12.4, 14, 2.5, 2.8, 0],
              [:-, :e, 19.6, 14, 2.5, 2.8, 0], [:-, :p, [[16, 17.4], [14.6, 20], [17.4, 20]]],
              [:-, :l, 14.2, 22.5, 14.2, 26, 0.9], [:-, :l, 17.8, 22.5, 17.8, 26, 0.9]],
      zzz: [[:+, :pl, [[8.5, 13], [17.5, 13], [8.5, 23], [17.5, 23]], 2.4],
            [:+, :pl, [[19, 6.5], [25, 6.5], [19, 12.5], [25, 12.5]], 1.7]],
      down: [[:+, :l, 16, 5.5, 16, 17, 3.4], [:+, :p, [[8.5, 15], [23.5, 15], [16, 23.5]]], [:+, :l, 8, 27, 24, 27, 2]],
      chair: [[:+, :l, 9.5, 5.5, 11, 16.5, 2.6], [:+, :box, 16.5, 17.2, 7, 1.7, 0.7], [:+, :l, 11, 18.5, 9.5, 26.5, 2.3],
              [:+, :l, 22, 18.5, 23.5, 26.5, 2.3], [:+, :l, 10.6, 22.5, 22.6, 22.5, 1.4]],
      kneel: [[:+, :c, 15, 7, 3], [:+, :l, 15, 11.5, 15, 18.5, 3], [:+, :l, 15, 18.5, 21, 21.5, 2.8],
              [:+, :l, 21, 21.5, 13, 25.5, 2.6], [:+, :l, 15, 13, 21, 15.5, 2.2]],
      web: [[:+, :ring, 16, 16, 3.6, 1], [:+, :ring, 16, 16, 7.2, 1], [:+, :ring, 16, 16, 10.8, 1.1],
            [:+, :l, 16, 4.5, 16, 27.5, 1.2], [:+, :l, 4.5, 16, 27.5, 16, 1.2], [:+, :l, 7.9, 7.9, 24.1, 24.1, 1.2],
            [:+, :l, 24.1, 7.9, 7.9, 24.1, 1.2], [:&, :c, 16, 16, 11.6]],
      flake: flake,
      moon: [[:+, :c, 15, 16, 9.5], [:-, :c, 19.5, 12.5, 8], [:+, :p, star(23, 20.5, 4, 3, 0.9)]],
      chain: [[:+, :ering, 12, 20, 6.4, 3.4, -45, 2], [:+, :ering, 20, 12, 6.4, 3.4, -45, 2]],
      roots: [[:+, :l, 16, 5, 16, 15, 3], [:+, :pl, [[16, 15], [11.5, 19], [8, 26]], 2], [:+, :l, 16, 15, 16, 27, 2],
              [:+, :pl, [[16, 15], [20.5, 19], [24, 26]], 2], [:+, :l, 11.5, 19, 7, 18.5, 1.4],
              [:+, :l, 20.5, 19, 25, 18.5, 1.4]],
      unseen: [[:+, :ering, 16, 16, 10.5, 5.8, 0, 2], [:+, :c, 16, 16, 3], *SLASH],
      drop: [[:+, :c, 16, 19.5, 6.6], [:+, :p, [[16, 4.5], [10, 17], [22, 17]]], [:-, :e, 13.2, 20, 1.2, 2.6, 25]],
      drops: [[:+, :g, :drop, 11.5, 12.5, 0.62], [:+, :g, :drop, 20.5, 19.5, 0.62]],
      sweat: [[:+, :g, :drop, 13.5, 17.5, 0.8], [:+, :c, 24, 9.5, 1.9], [:+, :c, 24.5, 24, 1.4]],
      vial: [[:+, :c, 16, 20, 7], [:+, :box, 16, 10.5, 2.6, 4.5, 0.6], [:+, :box, 16, 5.8, 3.8, 1.3, 0.6],
             [:-, :c, 13.5, 19, 1.5], [:-, :c, 18.5, 22.5, 1.2], [:-, :c, 17.5, 17, 0.8]],
      plague: [0, 120, 240].map { |deg|
        t = deg * Math::PI / 180
        [:+, :ring, 16 + 5.2 * Math.sin(t), 16 - 5.2 * Math.cos(t), 4.6, 2]
      } + [[:+, :c, 16, 16, 2.2], [:+, :ring, 16, 16, 7.6, 1.2]],
      question: [[:+, :arc, 16, 11.5, 5.2, 2.8, 270, 160], [:+, :l, 17.8, 16.4, 16, 19.5, 2.8], [:+, :c, 16, 24.6, 2]],
      hex: [[:+, :ring, 16, 16, 10.5, 1.4], [:+, :p, star(16, 16, 5, 9.2, 3.8, 180)]],
      spiral: [[:+, :pl, spiral(16, 16, 2.25, 1, 10.5, 54), 2.1]],
      flame: [[:+, :c, 16, 20, 7], [:+, :p, [[9.2, 18.5], [15, 4], [18, 10], [20.5, 8], [22.8, 18.5]]],
              [:-, :c, 16, 22.5, 2.8], [:-, :p, [[13.3, 22.5], [16, 14.5], [18.7, 22.5]]]],
      burst: [[:+, :p, star(16, 16, 8, 11.5, 5)]],
      bang: [[:+, :l, 16, 6.5, 16, 18, 3.6], [:+, :c, 16, 24, 2.3]],
      mute: [[:+, :box, 9.5, 16, 2.6, 3.6, 0.5], [:+, :p, [[11, 12.4], [17, 7], [17, 25], [11, 19.6]]],
             [:+, :l, 20, 12.5, 26, 19.5, 2], [:+, :l, 26, 12.5, 20, 19.5, 2]],
      sound: [[:+, :box, 8.5, 16, 2.4, 3.4, 0.5], [:+, :p, [[10, 12.6], [15.5, 7.5], [15.5, 24.5], [10, 19.4]]],
              [:+, :arc, 15.5, 16, 5, 1.8, 45, 135], [:+, :arc, 15.5, 16, 9, 1.8, 40, 140]],
      hearts: [[:+, :g, :heart, 12, 12.5, 0.6], [:+, :g, :heart, 20.5, 20, 0.6]],
      snail: [[:+, :ring, 17, 14.5, 7, 2.2], [:+, :pl, spiral(17, 14.5, 1.1, 0.6, 4.6, 22), 1.8],
              [:+, :l, 5.5, 23.5, 26, 23.5, 2.8], [:+, :l, 24.5, 23, 27, 17.5, 1.3], [:+, :c, 27, 17.2, 1]],
      wane: [[:+, :pl, [[6, 9], [12.5, 16.5], [16.5, 13], [23, 20.5]], 2.6], [:+, :p, [[26.5, 24.5], [18.5, 23], [25, 16.5]]]],
      leaf: [[:+, :e, 16, 16, 6.5, 11.5, 45], [:-, :l, 9.5, 22.5, 21, 11, 1.1], [:+, :l, 6, 26, 10, 22, 1.6],
             [:-, :c, 22.5, 9.5, 2.5]],
      disarm: [[:+, :l, 16, 5.5, 16, 20, 2.8], [:+, :l, 11, 20.5, 21, 20.5, 2.2], [:+, :l, 16, 21, 16, 26.5, 2.4], *SLASH],
      lock: [[:+, :box, 16, 20.5, 7.5, 6, 1.6], [:+, :arc, 16, 13, 5, 2.4, 270, 90], [:+, :l, 11, 13, 11, 15, 2.4],
             [:+, :l, 21, 13, 21, 15, 2.4], [:-, :c, 16, 19.5, 1.7], [:-, :box, 16, 22.5, 0.8, 2.2, 0.3]],
      watch: [[:+, :ring, 16, 17.5, 8.6, 2.3], [:+, :box, 16, 6.3, 2.6, 1.4, 0.5], [:+, :l, 22.5, 10, 24, 8.5, 1.8],
              [:+, :l, 16, 17.5, 16, 12, 2], [:+, :l, 16, 17.5, 19.8, 19.8, 1.8]],
      haste: [[:+, :p, [[5.5, 9], [16, 16], [5.5, 23]]], [:+, :p, [[16, 9], [26.5, 16], [16, 23]]]],
      wall: [[:+, :box, 10, 10, 5.2, 2.5, 0.5], [:+, :box, 22, 10, 5.2, 2.5, 0.5], [:+, :box, 6.6, 16, 1.8, 2.5, 0.5],
             [:+, :box, 16, 16, 5.2, 2.5, 0.5], [:+, :box, 25.4, 16, 1.8, 2.5, 0.5], [:+, :box, 10, 22, 5.2, 2.5, 0.5],
             [:+, :box, 22, 22, 5.2, 2.5, 0.5]],
      sparkle: [[:+, :p, star(14.5, 17, 4, 10, 2.4)], [:+, :p, star(24, 7.5, 4, 4.2, 1.1)]],
      urn: [[:+, :c, 16, 19, 6.8], [:+, :box, 16, 10.8, 3.2, 1.3, 0.5], [:+, :l, 16, 4, 16, 9.5, 1.1],
            [:+, :box, 16, 26.6, 4.4, 1.1, 0.5], [:-, :c, 13.4, 19, 1.1], [:-, :c, 18.6, 19, 1.1], [:-, :c, 16, 22, 1.1]],
      wing: [[:+, :e, 12.5, 12, 3, 8.5, 40], [:+, :e, 16.5, 16.5, 3, 8.5, 55], [:+, :e, 20, 21, 2.6, 7, 70]],
      coin: [[:+, :c, 16, 16, 10], [:-, :ring, 16, 16, 7.6, 1.2], [:-, :p, [[16, 10.5], [19.8, 16], [16, 21.5], [12.2, 16]]]],
      compass: [[:+, :ring, 16, 16, 10, 2], [:+, :p, [[16, 6.5], [18.6, 16], [16, 25.5], [13.4, 16]]], [:-, :c, 16, 16, 1.1]],
      group: [[:+, :c, 16, 10, 3.6], [:+, :c, 9, 12.5, 2.8], [:+, :c, 23, 12.5, 2.8], [:+, :e, 16, 22, 6, 5, 0],
              [:+, :e, 8.5, 22, 4.2, 4, 0], [:+, :e, 23.5, 22, 4.2, 4, 0], [:&, :box, 16, 15.5, 13, 10.5, 0]],
      claw: [[:+, :l, 8.5, 25, 14, 7, 2.3], [:+, :l, 13.5, 26, 19, 8, 2.3], [:+, :l, 18.5, 27, 24, 9, 2.3]],
      hazard: [[:+, :pstroke, [[16, 5], [27.5, 25.5], [4.5, 25.5]], 2.4], [:+, :l, 16, 11.5, 16, 18.5, 2.6],
               [:+, :c, 16, 22.2, 1.6]],
      alien: [[:+, :e, 16, 14.5, 8.6, 10.5, 0], [:&, :p, [[3, 3], [29, 3], [29, 16], [18.5, 27], [13.5, 27], [3, 16]]],
              [:-, :e, 11.8, 15, 2.6, 4.4, -35], [:-, :e, 20.2, 15, 2.6, 4.4, 35]],
      saucer: [[:+, :e, 16, 17.5, 12, 3.8, 0], [:+, :e, 16, 13.8, 5.6, 5, 0], [:-, :c, 10, 18, 1], [:-, :c, 16, 19, 1],
               [:-, :c, 22, 18, 1], [:+, :l, 12, 22.5, 10, 27, 1.3], [:+, :l, 20, 22.5, 22, 27, 1.3]],
      dot: [[:+, :c, 16, 16, 4.5]],
      gem: [[:+, :p, [[8.5, 11], [12.5, 6], [19.5, 6], [23.5, 11], [16, 26]]], [:-, :l, 9, 11.4, 23, 11.4, 1.1],
            [:-, :l, 13.6, 11.8, 16, 23.5, 0.9], [:-, :l, 18.4, 11.8, 16, 23.5, 0.9]],
      book: [[:+, :box, 16.5, 16, 8, 10, 1.2], [:-, :l, 11.5, 7.5, 11.5, 24.5, 1.3], [:-, :l, 14.5, 11.5, 21.5, 11.5, 1.1],
             [:-, :l, 14.5, 15, 21.5, 15, 1.1]],
      lens: [[:+, :ring, 14, 14, 6.6, 2.5], [:+, :l, 18.8, 18.8, 25, 25, 3.2]],
      chest: [[:+, :box, 16, 20, 10, 6, 1], [:+, :box, 16, 11.5, 10, 3.8, 2.6], [:-, :l, 6, 15.2, 26, 15.2, 1.3],
              [:-, :box, 16, 17.6, 1.7, 2.4, 0.4]],
      sack: [[:+, :c, 16, 19.5, 8], [:+, :p, [[12, 12.5], [20, 12.5], [18.6, 8], [13.4, 8]]], [:+, :l, 11, 6.5, 21, 6.5, 2.2],
             [:-, :l, 12.6, 12.4, 19.4, 12.4, 1]]
    }.freeze

    def self.valid?(spec)
      glyph, color = spec.to_s.split('.', 2)
      GLYPHS.key?(glyph&.to_sym) && COLORS.key?(color&.to_sym)
    end

    def self.file_name(spec) = "ic_#{spec.to_s.tr('.', '_')}_v#{VERSION}.png"

    def self.ring_name(step) = "ring_#{step}_v#{VERSION}.png"

    # Draws the icon (or ring) into dir unless it is there; returns its file name.
    def self.ensure_icon(dir, spec)
      name = file_name(spec)
      path = File.join(dir, name)
      return name if File.exist?(path)

      glyph, color = spec.to_s.split('.', 2)
      g = GLYPHS.fetch(glyph.to_sym)
      base = COLORS.fetch(color.to_sym)
      FileUtils.mkdir_p(dir)
      Art.png(path, PX, PX) { |x, y| icon_px(x, y, g, base) }
      name
    end

    def self.ensure_ring(dir, step)
      name = ring_name(step)
      path = File.join(dir, name)
      return name if File.exist?(path)

      FileUtils.mkdir_p(dir)
      Art.png(path, RING_PX, RING_PX) { |x, y| ring_px(x, y, step) }
      name
    end

    def self.aa(d, scale = U) = (0.5 - d * scale).clamp(0.0, 1.0)

    def self.dist(glyph, x, y)
      d = Float::INFINITY
      glyph.each do |op, shape, *a|
        s = shape_dist(shape, x, y, a)
        d = case op
            when :- then [d, -s].max
            when :& then [d, s].max
            else [d, s].min
            end
      end
      d
    end

    def self.shape_dist(shape, x, y, a)
      case shape
      when :c then Math.hypot(x - a[0], y - a[1]) - a[2]
      when :ring then (Math.hypot(x - a[0], y - a[1]) - a[2]).abs - a[3] / 2.0
      when :l then Art.capsule(x, y, a[0], a[1], a[2], a[3], a[4] / 2.0)
      when :p then Art.polygon(x, y, a[0])
      when :pstroke then Art.polygon(x, y, a[0]).abs - a[1] / 2.0
      when :pl then a[0].each_cons(2).map { |(ax, ay), (bx, by)| Art.capsule(x, y, ax, ay, bx, by, a[1] / 2.0) }.min
      when :e then ellipse(x, y, *a)
      when :ering then ellipse(x, y, *a[0, 5]).abs - a[5] / 2.0
      when :box then box(x, y, *a)
      when :arc then arc(x, y, *a)
      when :g then dist(GLYPHS.fetch(a[0]), 16 + (x - a[1]) / a[3], 16 + (y - a[2]) / a[3]) * a[3]
      else Float::INFINITY
      end
    end

    # A rotated ellipse; deg turns it clockwise on screen.
    def self.ellipse(x, y, cx, cy, rx, ry, deg)
      t = deg * Math::PI / 180
      dx = x - cx
      dy = y - cy
      Art.ellipse(dx * Math.cos(t) + dy * Math.sin(t), -dx * Math.sin(t) + dy * Math.cos(t), 0, 0, rx, ry)
    end

    def self.box(x, y, cx, cy, hw, hh, r)
      qx = (x - cx).abs - hw + r
      qy = (y - cy).abs - hh + r
      Math.hypot([qx, 0].max, [qy, 0].max) + [[qx, qy].max, 0].min - r
    end

    # A ring from angle a0 clockwise to a1, degrees from twelve o'clock.
    def self.arc(x, y, cx, cy, r, w, a0, a1)
      ang = Math.atan2(x - cx, cy - y) * 180 / Math::PI % 360
      span = (a1 - a0) % 360
      return (Math.hypot(x - cx, y - cy) - r).abs - w / 2.0 if (ang - a0) % 360 <= span

      [a0, a1].map do |deg|
        t = deg * Math::PI / 180
        Math.hypot(x - cx - r * Math.sin(t), y - cy + r * Math.cos(t))
      end.min - w / 2.0
    end

    # One pixel of a medallion: a soft shadow, a disc lit from the top left
    # with a bright rim, the glyph in white over its own shadow, then gloss.
    def self.icon_px(x, y, glyph, base)
      u = (x + 0.5) / U
      v = (y + 0.5) / U
      r = Math.hypot(u - 16, v - 16)
      px = [0, 0, 0, 0]
      px = Art.over(px, [0, 0, 0], ((16.1 - Math.hypot(u - 16, v - 16.9)) / 1.5).clamp(0.0, 1.0) * 0.42)
      disc = aa(r - 15.2)
      return px.map { |c| c.round.clamp(0, 255) } if disc <= 0

      t = (((16 - u) * 0.45 + (16 - v) * 0.9) / 15.0).clamp(-1.0, 1.0)
      k = 0.86 + 0.36 * t - 0.24 * ((r - 9) / 6.2).clamp(0.0, 1.0)
      px = Art.over(px, base.map { |c| (c * k).clamp(0, 255) }, disc)
      px = Art.over(px, [255, 255, 255], aa((r - 14.55).abs - 0.6) * disc * (0.5 + 0.35 * (16 - v) / 15.0).clamp(0.12, 0.85))
      px = Art.over(px, [0, 0, 0], aa((r - 13.75).abs - 0.3) * 0.32)
      if r < 14
        gs = 0.74
        gx = 16 + (u - 16) / gs
        shadow = dist(glyph, gx, 16 + (v - 16.9 + 0.0) / gs) * gs
        px = Art.over(px, [0, 0, 0], ((0.6 - shadow) / 1.4).clamp(0.0, 1.0) * 0.5)
        d = dist(glyph, gx, 16 + (v - 16) / gs) * gs
        shade = (v - 6) / 20.0
        px = Art.over(px, [255 - 30 * shade, 255 - 24 * shade, 255 - 12 * shade].map { |c| c.clamp(0, 255) }, aa(d))
      end
      gloss = ((0.5 - Art.ellipse(u, v, 16, 9.6, 10.8, 6.4)) / 2.0).clamp(0.0, 1.0)
      px = Art.over(px, [255, 255, 255], gloss * 0.2 * (1 - ((v - 3.4) / 12.0).clamp(0.0, 1.0)) * disc)
      px.map { |c| c.round.clamp(0, 255) }
    end

    # A white countdown ring: lit clockwise from twelve o'clock for step /
    # RING_STEPS of the way round, faint for the rest. A tint colors it.
    def self.ring_px(x, y, step)
      c = RING_PX / 2.0
      s = RING_PX / 22.0
      dx = x + 0.5 - c
      dy = y + 0.5 - c
      r = Math.hypot(dx, dy) / s
      a = aa((r - 10.1).abs - 0.8, s)
      return [255, 255, 255, 0] if a <= 0

      ang = Math.atan2(dx, -dy) * 180 / Math::PI % 360
      lit = ang <= 360.0 * step / RING_STEPS
      [255, 255, 255, (a * (lit ? 255 : 56)).round]
    end
  end

  # The Roundtime part's art, drawn white (a tint colors it) into small PNGs
  # the first time: the dial in DIAL_STEPS, the hourglass's frame and its
  # sand in GLASS_STEPS, a lit and a spent block, and the badges shown when
  # the neon art is not installed (an octagon for roundtime, a diamond for
  # cast roundtime). Each lit shape carries a soft glow of its own.
  module RtArt
    VERSION = 1
    DIAL_PX = 120
    DIAL_STEPS = 48
    DIAL_R = 47.0 # the ring's middle, in pixels from the centre
    DIAL_W = 9.0 # the ring's width
    GLASS_W = 72
    GLASS_H = 108
    GLASS_U = 3.0 # image pixels per hourglass unit (a 24 by 36 unit box)
    GLASS_STEPS = 24
    BLOCK_PX = 40
    BLOCK_CORE = 24 # the block itself, inside its glow
    BADGE_PX = 64
    TOP_BULB = [[5, 5], [19, 5], [19, 9], [17.2, 12.6], [13.4, 16.8], [10.6, 16.8], [6.8, 12.6], [5, 9]].freeze
    BOTTOM_BULB = TOP_BULB.map { |x, y| [x, 36 - y] }.reverse.freeze

    def self.dial_name(step) = "rt_dial_#{step}_v#{VERSION}.png"
    # For a ring the browser sweeps: the faint track with its lens, and the
    # lit ring alone (no track, no lens), which the browser cuts to the
    # part of the roundtime left.
    def self.track_name = "rt_track_v#{VERSION}.png"
    def self.lit_name = "rt_lit_v#{VERSION}.png"
    def self.sand_name(step) = "rt_sand_#{step}_v#{VERSION}.png"
    def self.glass_name = "rt_glass_v#{VERSION}.png"
    def self.block_name(on) = "rt_block_#{on ? 'on' : 'off'}_v#{VERSION}.png"
    def self.badge_name(kind) = "rt_badge_#{kind}_v#{VERSION}.png"

    def self.names
      (0..DIAL_STEPS).map { |k| dial_name(k) } + (0..GLASS_STEPS).map { |k| sand_name(k) } +
        [glass_name, block_name(true), block_name(false), badge_name(:hard), badge_name(:cast), track_name, lit_name]
    end

    # Draws whatever is missing into dir.
    def self.ensure(dir)
      FileUtils.mkdir_p(dir)
      (0..DIAL_STEPS).each { |k| draw(dir, dial_name(k), DIAL_PX, DIAL_PX) { |x, y| dial_px(x, y, k) } }
      draw(dir, track_name, DIAL_PX, DIAL_PX) { |x, y| dial_px(x, y, 1, only: :track) }
      draw(dir, lit_name, DIAL_PX, DIAL_PX) { |x, y| dial_px(x, y, DIAL_STEPS, only: :lit) }
      draw(dir, glass_name, GLASS_W, GLASS_H) { |x, y| glass_px(x, y) }
      (0..GLASS_STEPS).each { |k| draw(dir, sand_name(k), GLASS_W, GLASS_H) { |x, y| sand_px(x, y, k) } }
      [true, false].each { |on| draw(dir, block_name(on), BLOCK_PX, BLOCK_PX) { |x, y| block_px(x, y, on) } }
      %i[hard cast].each { |kind| draw(dir, badge_name(kind), BADGE_PX, BADGE_PX) { |x, y| badge_px(x, y, kind) } }
    end

    def self.draw(dir, name, w, h, &blk)
      path = File.join(dir, name)
      Art.png(path, w, h, &blk) unless File.exist?(path)
    end

    def self.aa(d) = (0.5 - d).clamp(0.0, 1.0)
    def self.glow(d, reach, strength) = d <= 0 ? strength : strength * Math.exp(-((d / reach)**2))
    def self.white(a, shade = 1.0) = [255 * shade, 255 * shade, 255 * shade, a * 255].map { |c| c.round.clamp(0, 255) }

    # A ring lit clockwise from twelve o'clock for step / DIAL_STEPS of the
    # way round, glowing, round at its ends; faint for the rest, with a faint
    # lens inside while any of it is lit.
    # only: :track draws the faint ring and lens alone, :lit the lit ring alone.
    def self.dial_px(x, y, step, only: nil)
      c = DIAL_PX / 2.0
      dx = x + 0.5 - c
      dy = y + 0.5 - c
      r = Math.hypot(dx, dy)
      band = (r - DIAL_R).abs - DIAL_W / 2
      a = aa(band) * 0.16
      a = [a, 0.07].max if step.positive? && r < DIAL_R - DIAL_W / 2
      return white(a) if only == :track

      a = 0.0 if only == :lit
      lit = if step >= DIAL_STEPS then band
            elsif step.positive? then Icons.arc(dx, dy, 0, 0, DIAL_R, DIAL_W, 0, 360.0 * step / DIAL_STEPS)
            end
      return white(a) unless lit

      core = aa(lit)
      a = [a, core, glow([lit, 0].max, 6.0, 0.5) * (1 - core)].max
      # A tube: brightest along the ring's middle.
      shade = core.positive? ? 1.0 - 0.22 * (((r - DIAL_R) / (DIAL_W / 2)).clamp(-1.0, 1.0)**2) : 1.0
      white(a, shade)
    end

    def self.bulbs(u, v)
      neck = Icons.box(u, v, 12, 18, 1.4, 1.6, 0.4)
      [Art.polygon(u, v, TOP_BULB), Art.polygon(u, v, BOTTOM_BULB), neck].min
    end

    # The hourglass's frame: two plates, two posts and the glass between.
    def self.glass_px(x, y)
      u = (x + 0.5) / GLASS_U
      v = (y + 0.5) / GLASS_U
      plates = [Icons.box(u, v, 12, 3.2, 9.6, 1.3, 0.6), Icons.box(u, v, 12, 32.8, 9.6, 1.3, 0.6)].min
      posts = [Art.capsule(u, v, 3.6, 4, 3.6, 32, 0.5), Art.capsule(u, v, 20.4, 4, 20.4, 32, 0.5)].min
      solid = [plates, posts].min * GLASS_U
      line = (bulbs(u, v).abs - 0.45) * GLASS_U
      a = [aa(solid), aa(line) * 0.9, glow([line, 0].max, 4.0, 0.22), glow([solid, 0].max, 3.0, 0.3)].max
      white(a, aa(solid).positive? ? 1.0 - 0.3 * ((v - 3.2).abs.clamp(0, 1.3) / 1.3) : 1.0)
    end

    # The sand step / GLASS_STEPS of the way through: what is left in the
    # top bulb, a heap in the bottom one, and the stream between.
    def self.sand_px(x, y, step)
      u = (x + 0.5) / GLASS_U
      v = (y + 0.5) / GLASS_U
      left = step.to_f / GLASS_STEPS
      top = [Art.polygon(u, v, TOP_BULB) + 0.5, (17.8 - 12.0 * left) - v].max
      level = 32.2 - 12.0 * (1 - left) - 1.4 * (1 - left) * (1 - ((u - 12) / 7.0)**2).clamp(0.0, 1.0)
      heap = [Art.polygon(u, v, BOTTOM_BULB) + 0.5, level - v].max
      sand = [top, heap].min
      sand = [sand, Art.capsule(u, v, 12, 16.6, 12, level, 0.35)].min if step.positive? && step < GLASS_STEPS
      d = sand * GLASS_U
      white([aa(d), glow([d, 0].max, 3.0, 0.35)].max, aa(d).positive? ? 1.0 - 0.18 * ((v - 18).abs / 13.0) : 1.0)
    end

    # A lit block (rounded, darker at its foot, glowing) or a spent one (a faint outline).
    def self.block_px(x, y, on)
      c = BLOCK_PX / 2.0
      half = BLOCK_CORE / 2.0
      d = Icons.box(x + 0.5, y + 0.5, c, c, half, half, 4)
      return white([aa(d.abs - 0.9) * 0.5, aa(d) * 0.1].max) unless on

      core = aa(d)
      shade = 1.0 - 0.26 * ((y + 0.5 - (c - half)) / BLOCK_CORE).clamp(0.0, 1.0)
      shade = [shade + 0.12 * aa((y + 0.5 - (c - half + 5)).abs - 1.5), 1.0].min
      white([core, glow([d, 0].max, 5.0, 0.55) * (1 - core)].max, core.positive? ? shade : 1.0)
    end

    # An octagon (roundtime) or a diamond (cast roundtime): lit from the top
    # left, a bright rim, a soft shadow under it.
    def self.badge_px(x, y, kind)
      c = BADGE_PX / 2.0
      pts = if kind == :hard
              (0...8).map { |i| t = (22.5 + i * 45) * Math::PI / 180; [c + 27 * Math.sin(t), c - 27 * Math.cos(t)] }
            else
              [[c, c - 29], [c + 29, c], [c, c + 29], [c - 29, c]]
            end
      d = Art.polygon(x + 0.5, y + 0.5, pts) + (kind == :hard ? 0 : 1.5)
      shadow = Art.polygon(x + 0.5, y - 1.5, pts)
      px = Art.over([0, 0, 0, 0], [0, 0, 0], glow([shadow, 0].max, 2.0, 0.35))
      body = aa(d)
      return px.map { |v| v.round.clamp(0, 255) } if body <= 0

      lift = (((c - x) * 0.4 + (c - y) * 0.9) / c).clamp(-1.0, 1.0)
      k = 0.82 + 0.18 * lift
      px = Art.over(px, [255 * k, 255 * k, 255 * k], body)
      px = Art.over(px, [255, 255, 255], aa((d + 3.2).abs - 1.0) * body * 0.75)
      px = Art.over(px, [0, 0, 0], aa((d + 5.2).abs - 0.5) * 0.25)
      px.map { |v| v.round.clamp(0, 255) }
    end
  end
end
