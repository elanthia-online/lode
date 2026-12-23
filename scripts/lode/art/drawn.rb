# The art the suite draws for itself, and colour helpers.

module Lode
  def self.rgb(r, g, b, a = 1.0) = { r: r, g: g, b: b, a: a }

  # Palette sampled from Saga's player panel.
  BG      = rgb(27, 33, 45)
  TRACK   = rgb(41, 49, 64)

  # The usual background (the BG palette's 'usual' block): Saga navy. The rest were the BG button's
  # own choices before it showed the SETTINGS palette; kept so the list stays the same.
  BACKGROUNDS = %w[#1b212d #000000 #202024 #28303c #101830 #0e282c #14241a #28182c #301216 #2c2018].freeze

  # '#rrggbb' => rgb, or nil when it is not a color.
  def self.hex_rgb(hex)
    return unless hex.to_s =~ /\A#?(\h{2})(\h{2})(\h{2})\z/

    rgb(Regexp.last_match(1).hex, Regexp.last_match(2).hex, Regexp.last_match(3).hex)
  end

  # Empty bar tracks are the background lifted a little, as Saga's are.
  def self.track_for(bg) = rgb(*[bg[:r] + 14, bg[:g] + 16, bg[:b] + 19].map { |c| c.clamp(0, 255) })

  def self.track = Thread.current[:lode_track] || TRACK
  CAPTION = rgb(182, 184, 190)
  VALUE   = rgb(234, 236, 242)
  DARK    = rgb(0, 0, 0) # text on anything lit
  # Menus, dialogs and boxes: black, with a thin light outline.
  PANEL_BG   = rgb(0, 0, 0, 0.97)
  PANEL_EDGE = rgb(214, 216, 222)
  EDGE       = rgb(214, 216, 222) # a button's outline
  EDGE_DIM   = rgb(150, 158, 172, 0.4) # one that does nothing now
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

  # A vital bar's fill, and in black and white.
  BAR_FILL = {
    health: rgb(226, 90, 58), mana: rgb(106, 134, 240), stamina: rgb(224, 154, 30), spirit: rgb(214, 221, 230), gold: rgb(232, 200, 120),
    mind: rgb(84, 168, 148), stance: rgb(127, 154, 208), burden: rgb(214, 150, 58), atp: rgb(105, 150, 246), essence: rgb(186, 124, 222)
  }.freeze
  BAR_FILL_MONO = rgb(255, 255, 255)

  # An injury badge's colour: a wound's by its rank (yellow, orange, red), a
  # scar's grey, the nerves' blue; the rank is printed on it. In black and
  # white a wound is black and a scar white, each ringed in the other.
  BADGE = { wound: [rgb(242, 193, 74), rgb(240, 138, 60), rgb(226, 64, 47)].freeze, scar: rgb(160, 174, 200), nerve: rgb(105, 150, 246) }.freeze
  BADGE_PX = 11
  # @return its fill, its ring and its number's colour
  def self.badge_colors(kind, rank)
    white = BAR_FILL_MONO
    return kind == :scar ? [white, DARK, DARK] : [DARK, white, white] if mono?

    fill = kind == :wound ? BADGE[:wound][rank.to_i.clamp(1, 3) - 1] : BADGE[kind]
    [fill, DARK, kind == :wound && rank.to_i == 3 ? white : DARK]
  end

  # Draws the figure, eyes, badge and bar pieces as PNGs. Original art in the
  # style of Saga's player panel, made from signed distances so it needs no gems.
  module Art
    VERSION = 3
    SS = 3 # pixels per dialog pixel
    FIG_W = 90
    FIG_H = 126
    RADIUS = 3
    CAP_HEIGHTS = [17, 13, 11, 9, 6].freeze

    def self.files
      f = { figure: "figure_v#{VERSION}.png", dot: "dot_v#{VERSION}.png", eye: "eye_v#{VERSION}.png", solid: 'solid_v1.png' }
      CAP_HEIGHTS.each do |h|
        f[:"cap_l_#{h}"] = "cap_l_#{h}_v#{VERSION}.png"
        f[:"cap_r_#{h}"] = "cap_r_#{h}_v#{VERSION}.png"
        f[:"edge_l_#{h}"] = "edge_l_#{h}_v#{VERSION}.png"
        f[:"edge_r_#{h}"] = "edge_r_#{h}_v#{VERSION}.png"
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
        when 'solid' then png(path, 4, 4) { [255, 255, 255, 255] } # tinted, any color: the timer bars
        when 'eye' then png(path, 14 * SS, 8 * SS) { |x, y| eye_px((x + 0.5) / SS, (y + 0.5) / SS) }
        when /\A(?:cap|edge)_([lr])_(\d+)\z/
          side = Regexp.last_match(1)
          h = Regexp.last_match(2).to_i
          r = [RADIUS, h / 2.0].min
          line = key.to_s.start_with?('edge') ? 1.0 : nil
          png(path, (r * SS).ceil, h * SS) { |x, y| cap_px((x + 0.5) / SS, (y + 0.5) / SS, r, h, side, line) }
        when /\Agrad_(\w+)\z/
          from, to, = GRADIENTS.fetch(Regexp.last_match(1).to_sym)
          png(path, 64, 2) { |x, _y| from.zip(to).map { |a, b| a + (b - a) * x / 63.0 }.map(&:round) + [255] }
        end
      end
      if doll && File.file?(doll)
        copy = File.join(dir, Lode::DOLL_FILE)
        fresh = File.exist?(copy) && File.size(copy) == File.size(doll) && File.mtime(copy) >= File.mtime(doll)
        FileUtils.cp(doll, copy) unless fresh
        names[:doll] = Lode::DOLL_FILE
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
      place(path, data)
    end

    # Writes a file whole or not at all. Every character's LODE draws into
    # the same folder, and two started together draw the same picture: each
    # writes a file of its own beside it and renames it in. When the rename
    # is refused because the other one's is there already, that one serves.
    def self.place(path, data)
      tmp = "#{path}.#{Process.pid}-#{Thread.current.object_id}.tmp"
      File.binwrite(tmp, data)
      File.rename(tmp, path)
    rescue SystemCallError
      FileUtils.rm_f(tmp) rescue nil
      raise unless File.file?(path)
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

    # The rounded end of a bar, white so a tint colors it; line: only its outline, that thick.
    def self.cap_px(x, y, r, h, side, line = nil)
      cx = side == 'l' ? r : 0.0
      cy = y.clamp(r, h - r)
      dx = side == 'l' ? [cx - x, 0].max : [x - cx, 0].max
      d = Math.hypot(dx, y - cy) - r
      a = (0.5 - d * SS).clamp(0.0, 1.0)
      a -= (0.5 - (d + line) * SS).clamp(0.0, 1.0) if line
      [255, 255, 255, (a * 255).round]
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
    STITCHES = [[:+, :l, 7, 26, 25, 26, 1.7], [:+, :l, 11, 23.8, 11, 28.2, 1.5], [:+, :l, 16, 23.8, 16, 28.2, 1.5], [:+, :l, 21, 23.8, 21, 28.2, 1.5]].freeze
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
             [:-, :l, 12.6, 12.4, 19.4, 12.4, 1]],
      # The hotbars' own.
      bone: [[:+, :l, 11, 21, 21, 11, 3.6], [:+, :c, 8.4, 20.4, 3], [:+, :c, 11.6, 23.6, 3], [:+, :c, 20.4, 8.4, 3], [:+, :c, 23.6, 11.6, 3]],
      hand: [[:+, :box, 15.5, 20.5, 6, 5.8, 2.6], [:+, :l, 10.9, 18, 10.3, 9.5, 2.6], [:+, :l, 14.1, 17, 14, 6.5, 2.6],
             [:+, :l, 17.3, 17, 17.6, 7, 2.6], [:+, :l, 20.3, 18, 21.2, 10, 2.4], [:+, :l, 20, 22.5, 25.5, 16.5, 2.8]],
      pulse: [[:+, :pl, [[4.5, 17], [10.5, 17], [13.5, 8], [18, 25], [21, 17], [27.5, 17]], 2.5]],
      head: [[:+, :c, 16.5, 13, 8.5], [:+, :p, [[8.5, 12], [5.5, 18.5], [10.5, 19]]], [:+, :box, 14.5, 19.5, 5, 2.4, 1],
             [:+, :box, 18, 23.5, 4.6, 4, 1], [:-, :pl, spiral(17, 12.5, 1.6, 0.8, 5.2, 30), 1.5]],
      lungs: [[:+, :e, 10, 19, 4.1, 8, 14], [:+, :e, 22, 19, 4.1, 8, -14], [:-, :l, 16, 12, 16, 28, 1.8], [:+, :l, 16, 4.5, 16, 12.5, 2.6],
              [:+, :l, 16, 12, 11.5, 16, 1.6], [:+, :l, 16, 12, 20.5, 16, 1.6]],
      scales: [[:+, :l, 16, 5.5, 16, 26, 2], [:+, :l, 7, 9, 25, 9, 2], [:+, :l, 11, 26.5, 21, 26.5, 2.2],
               [:+, :l, 7.5, 9, 4.5, 17, 0.9], [:+, :l, 7.5, 9, 10.5, 17, 0.9], [:+, :p, [[3, 17], [12, 17], [9.8, 21], [5.2, 21]]],
               [:+, :l, 24.5, 9, 21.5, 17, 0.9], [:+, :l, 24.5, 9, 27.5, 17, 0.9], [:+, :p, [[20, 17], [29, 17], [26.8, 21], [22.2, 21]]]],
      sun: [[:+, :c, 16, 16, 5.6]] + (0...8).map { |i|
        t = i * Math::PI / 4
        [:+, :l, 16 + 8.4 * Math.sin(t), 16 - 8.4 * Math.cos(t), 16 + 11.6 * Math.sin(t), 16 - 11.6 * Math.cos(t), 2.2]
      },
      eye: [[:+, :ering, 16, 16, 10.5, 6.2, 0, 2], [:+, :c, 16, 16, 3.4], [:-, :c, 17.2, 14.8, 1]],
      target: [[:+, :ring, 16, 16, 10.2, 2.1], [:+, :ring, 16, 16, 5.6, 2], [:+, :c, 16, 16, 1.9]],
      cross_hair: [[:+, :ring, 16, 16, 7.6, 2], [:+, :l, 16, 4.5, 16, 12, 2], [:+, :l, 16, 20, 16, 27.5, 2], [:+, :l, 4.5, 16, 12, 16, 2],
                   [:+, :l, 20, 16, 27.5, 16, 2]],
      paw: [[:+, :e, 16, 20.5, 5.8, 4.8, 0], [:+, :e, 8.8, 15.2, 2.2, 2.9, -20], [:+, :e, 13, 10, 2.3, 3.1, -6],
            [:+, :e, 19, 10, 2.3, 3.1, 6], [:+, :e, 23.2, 15.2, 2.2, 2.9, 20]],
      knife: [[:+, :p, [[24.5, 4.5], [26.5, 8.5], [16.5, 20.5], [12, 16.5]]], [:+, :l, 11.8, 20.2, 6.5, 25.5, 3.8], [:-, :l, 10, 15.5, 17, 22, 1.1]],
      rage: [[:+, :c, 16, 16, 10.2], [:-, :l, 9.5, 11, 14, 14, 1.9], [:-, :l, 22.5, 11, 18, 14, 1.9], [:-, :c, 12.2, 15.4, 1.4],
             [:-, :c, 19.8, 15.4, 1.4], [:-, :arc, 16, 24.5, 5.4, 1.9, 310, 50]],
      wave: [9.5, 16, 22.5].map { |y| [:+, :pl, (0..24).map { |i| [5 + i * 22 / 24.0, y - 2 * Math.sin(i * Math::PI / 6)] }, 2.3] },
      fog: [[:+, :l, 6.5, 9, 19, 9, 2.7], [:+, :l, 12, 14, 26, 14, 2.7], [:+, :l, 6, 19, 21, 19, 2.7], [:+, :l, 12, 24, 24, 24, 2.7]],
      mushroom: [[:+, :c, 16, 16, 10.2], [:&, :box, 16, 10.5, 12, 6, 0], [:+, :box, 16, 21, 3.3, 5.5, 1.6], [:-, :c, 11.6, 11.8, 1.7],
                 [:-, :c, 17.8, 9.4, 1.9], [:-, :c, 21.6, 13.4, 1.3]],
      broom: [[:+, :l, 25.5, 4.5, 16.5, 15.5, 2.2], [:+, :p, [[12.5, 13.5], [19, 19], [13.5, 28], [4.5, 21]]], [:-, :l, 11.2, 14.6, 18.2, 20.6, 1],
              [:-, :l, 13, 20, 9.8, 24.6, 0.9], [:-, :l, 10.4, 17.8, 7.2, 22.4, 0.9]],
      ghost: [[:+, :c, 16, 13.5, 8], [:+, :box, 16, 19.5, 8, 6.5, 0], [:-, :c, 10.7, 27, 2.3], [:-, :c, 16, 27, 2.3], [:-, :c, 21.3, 27, 2.3],
              [:-, :e, 13, 13, 1.5, 2.2, 0], [:-, :e, 19, 13, 1.5, 2.2, 0]],
      stars: [[:+, :p, star(11, 11.5, 5, 6.2, 2.6)], [:+, :p, star(23, 9.5, 5, 4, 1.7)], [:+, :p, star(20, 21.5, 5, 6, 2.5)]],
      heartbreak: [[:+, :c, 11.6, 12.6, 5], [:+, :c, 20.4, 12.6, 5], [:+, :p, [[7, 15], [25, 15], [16, 26]]],
                   [:-, :pl, [[16.5, 7], [13.5, 12.5], [18.5, 16], [15.5, 27]], 1.8]],
      hammer: [[:+, :l, 8, 26, 18, 13.5, 2.9], [:+, :p, [[12.5, 7.5], [16.5, 4.5], [27, 13], [23.5, 17.5]]]],
      cycle: [[:+, :arc, 16, 16, 8.4, 2.7, 25, 165], [:+, :arc, 16, 16, 8.4, 2.7, 205, 345], [:+, :p, [[19.5, 4], [19.5, 12.4], [13.2, 8.2]]],
              [:+, :p, [[12.5, 28], [12.5, 19.6], [18.8, 23.8]]]],
      swap: [[:+, :l, 6, 11, 21, 11, 2.7], [:+, :p, [[20, 5.8], [27.5, 11], [20, 16.2]]], [:+, :l, 26, 21, 11, 21, 2.7],
             [:+, :p, [[12, 15.8], [4.5, 21], [12, 26.2]]]],
      up: [[:+, :p, [[16, 4.5], [25, 14.5], [7, 14.5]]], [:+, :l, 16, 13, 16, 19, 5], [:+, :l, 11.5, 24.5, 20.5, 24.5, 2.6]],
      knot: [[:+, :ering, 11.5, 16, 6, 4.4, 0, 2.4], [:+, :ering, 20.5, 16, 6, 4.4, 0, 2.4]],
      broken_chain: [[:+, :ering, 10.5, 21.5, 6, 3.4, -45, 2], [:+, :ering, 21.5, 10.5, 6, 3.4, -45, 2], [:-, :l, 9, 9, 23, 23, 3],
                     [:+, :l, 10, 7, 11.5, 10.5, 1.5], [:+, :l, 7, 10, 10.5, 11.5, 1.5]],
      globe: [[:+, :ring, 16, 16, 10.4, 2], [:+, :ering, 16, 16, 4.4, 10.4, 0, 1.6], [:+, :l, 6, 16, 26, 16, 1.6]],
      static: [[:+, :pl, [[5, 10], [9, 7], [13, 13], [17, 7], [21, 13], [25, 7], [27, 10]], 2.1],
               [:+, :pl, [[5, 17], [9, 14], [13, 20], [17, 14], [21, 20], [25, 14], [27, 17]], 2.1],
               [:+, :pl, [[5, 24], [9, 21], [13, 27], [17, 21], [21, 27], [25, 21], [27, 24]], 2.1]],
      play: [[:+, :p, [[10.5, 6.5], [26, 16], [10.5, 25.5]]]],
      keys: [[:+, :box, 16, 16, 11, 7, 2], *[10, 14, 18, 22].flat_map { |x| [[:-, :box, x, 13, 1.1, 1.1, 0.2]] }, [:-, :box, 16, 18.6, 6, 1.2, 0.3]],
      temple: [[:+, :p, [[16, 4.5], [27, 11.5], [5, 11.5]]], [:+, :l, 9, 13, 9, 23, 2.6], [:+, :l, 16, 13, 16, 23, 2.6], [:+, :l, 23, 13, 23, 23, 2.6],
               [:+, :l, 6, 25.5, 26, 25.5, 2.6]],
      candle: [[:+, :box, 16, 20.5, 3.4, 6.5, 0.6], [:+, :c, 16, 9.2, 2.6], [:+, :p, [[13.6, 8.6], [16, 3.4], [18.4, 8.6]]], [:+, :l, 10, 27, 22, 27, 1.8]],
      mask: [[:+, :p, [[5, 10], [16, 12.5], [27, 10], [25.5, 18], [20, 22], [16, 18.5], [12, 22], [6.5, 18]]], [:-, :e, 11, 15.3, 2.7, 1.8, 12],
             [:-, :e, 21, 15.3, 2.7, 1.8, -12]],
      shield_one: [[:+, :p, SHIELD], [:-, :l, 16, 10.5, 16, 20.5, 2.4]],
      shield_two: [[:+, :p, SHIELD], [:-, :l, 13, 10.5, 13, 20, 2.2], [:-, :l, 19, 10.5, 19, 20, 2.2]],
      shield_star: [[:+, :p, SHIELD], [:-, :p, star(16, 14.8, 5, 6.2, 2.6)]],
      star: [[:+, :p, star(16, 16.8, 5, 12, 5)]],
      mountain: [[:+, :p, [[3.5, 25.5], [12.5, 7], [17.5, 16.5], [20.5, 12], [28.5, 25.5]]], [:-, :pl, [[8.6, 16], [11, 18], [13, 15.5], [15.2, 18.2]], 1.4]],
      dome: [[:+, :arc, 16, 23, 11, 2.6, 270, 90], [:+, :arc, 16, 23, 5.8, 2.4, 270, 90], [:+, :l, 4.5, 25, 27.5, 25, 2.6]],
      static_ring: [[:+, :g, :static, 16, 16, 0.6], [:+, :ring, 16, 16, 11, 1.9]],
      heart_ring: [[:+, :g, :heart, 16, 16.4, 0.66], [:+, :ring, 16, 16, 11, 1.9]],
      hand_scar: [[:+, :g, :hand, 16, 12.6, 0.8], *STITCHES],
      pulse_scar: [[:+, :g, :pulse, 16, 12.6, 0.86], *STITCHES],
      head_scar: [[:+, :g, :head, 16, 12.6, 0.76], *STITCHES],
      lungs_scar: [[:+, :g, :lungs, 16, 12.2, 0.76], *STITCHES]
    }.freeze

    def self.ring_name(step) = "ring_#{step}_v#{VERSION}.png"

    # Draws the ring into dir unless it is there; returns its file name.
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
end
