# The few hotbar pictures that are drawn rather than painted, as white strokes.

module Lode
  # For what has no picture in scripts/lode/pictures: white on nothing, so a tint colors it. A picture
  # is a list of strokes on a 48 unit grid, each "mode path": s (stroke),
  # f (filled), o (an outline that covers what is under it) and x (rubbed
  # out), with a width if not the usual, and m in front to mirror it too.
  # Paths: P points, S a smooth line through points, both closed by Z;
  # O x y r a circle; E x y rx ry turn; A x y r from to, an arc in degrees
  # clockwise from the top. "@name x y size" puts another picture there.
  module Line
    VERSION = 34
    PX = 96
    GRID = 48.0
    WIDTH = 2.3

    def self.smooth(pts, closed)
      n = pts.size
      at = ->(i) { closed ? pts[i % n] : pts[i.clamp(0, n - 1)] }
      out = (0...(closed ? n : n - 1)).flat_map do |i|
        a = at.(i - 1)
        b = at.(i)
        c = at.(i + 1)
        d = at.(i + 2)
        (0...6).map do |k|
          t = k / 6.0
          [0, 1].map do |j|
            0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t**3)
          end
        end
      end
      closed ? out : out << pts.last
    end

    # A point at deg clockwise from the top of an ellipse turned by turn.
    def self.round(cx, cy, rx, ry, deg, turn = 0)
      t = deg * Math::PI / 180
      a = turn * Math::PI / 180
      x = rx * Math.sin(t)
      y = -ry * Math.cos(t)
      [cx + x * Math.cos(a) - y * Math.sin(a), cy + x * Math.sin(a) + y * Math.cos(a)]
    end

    # [[points, closed], ...] of a path.
    def self.paths(text)
      text.scan(/([PSOEA])([^PSOEA]*)/).map do |kind, rest|
        n = rest.scan(/-?[\d.]+/).map(&:to_f)
        closed = rest.include?('Z')
        case kind
        when 'O' then [(0...28).map { |i| round(n[0], n[1], n[2], n[2], i * 360 / 28.0) }, true]
        when 'E' then [(0...28).map { |i| round(n[0], n[1], n[2], n[3], i * 360 / 28.0, n[4] || 0) }, true]
        when 'A' then [(0..16).map { |i| round(n[0], n[1], n[2], n[2], n[3] + (n[4] - n[3]) * i / 16.0) }, false]
        else
          pts = n.each_slice(2).to_a
          [kind == 'S' ? smooth(pts, closed) : pts, closed]
        end
      end
    end

    # A picture as [mode, width, paths], in image pixels.
    def self.strokes(name, x = 0.0, y = 0.0, size = 1.0)
      k = PX / GRID
      PICTURES.fetch(name).flat_map do |line|
        if line.start_with?('@')
          other, ox, oy, os = line.delete_prefix('@').split
          next strokes(other.to_sym, x + ox.to_f * size, y + oy.to_f * size, size * (os || 1).to_f)
        end
        head, path = line.split(' ', 2)
        mode = head.delete('m')[0]
        wide = head[/[\d.]+/]&.to_f || (mode == 'f' ? 0 : WIDTH / size)
        found = paths(path)
        found += found.map { |pts, closed| [pts.map { |px, py| [GRID - px, py] }, closed] } if head.start_with?('m')
        [[mode, wide * size * k, found.map { |pts, closed| [pts.map { |px, py| [(x + px * size) * k, (y + py * size) * k] }, closed] }]]
      end
    end

    # How far each pixel near some paths is from them; inside a closed one
    # (unless it is only stroked) below zero.
    def self.field(paths, reach, filled)
      far = Array.new(PX * PX, 1e9)
      paths.each do |pts, closed|
        segs = pts.each_cons(2).to_a
        segs << [pts.last, pts.first] if closed || pts.size == 1
        mine = filled && closed ? Array.new(PX * PX, 1e9) : far
        segs.each { |from, to| near(mine, from, to, reach) }
        fill(far, mine, segs) unless mine.equal?(far)
      end
      far
    end

    def self.near(mine, from, to, reach)
      ax, ay = from
      bx, by = to
      dx = bx - ax
      dy = by - ay
      len = dx * dx + dy * dy
      ([([ay, by].min - reach).floor, 0].max..[([ay, by].max + reach).ceil, PX - 1].min).each do |j|
        ([([ax, bx].min - reach).floor, 0].max..[([ax, bx].max + reach).ceil, PX - 1].min).each do |i|
          px = i + 0.5 - ax
          py = j + 0.5 - ay
          t = len.zero? ? 0 : ((px * dx + py * dy) / len).clamp(0.0, 1.0)
          d = Math.hypot(px - t * dx, py - t * dy)
          at = j * PX + i
          mine[at] = d if d < mine[at]
        end
      end
    end

    def self.fill(far, mine, segs)
      PX.times do |j|
        y = j + 0.5
        cuts = segs.filter_map { |(ax, ay), (bx, by)| ax + (y - ay) * (bx - ax) / (by - ay) if (ay > y) != (by > y) }
        PX.times do |i|
          at = j * PX + i
          d = mine[at]
          d = -d if cuts.count { |c| c < i + 0.5 }.odd?
          far[at] = d if d < far[at]
        end
      end
    end

    def self.file_name(name) = "la_#{name}_v#{VERSION}.png"

    def self.ensure(dir, name)
      path = File.join(dir, file_name(name))
      return if File.exist?(path)

      FileUtils.mkdir_p(dir)
      dots = ink(name.to_sym)
      Art.png(path, PX, PX) { |x, y| [255, 255, 255, (dots[y * PX + x] * 255).round] }
    end

    # One of the icons' glyphs without its medallion.
    def self.plain(glyph)
      unit = 25.0 / PX
      shape = Icons::GLYPHS.fetch(glyph)
      Array.new(PX * PX) { |at| Icons.aa(Icons.dist(shape, 16 + ((at % PX) + 0.5 - PX / 2) * unit, 16 + ((at / PX) + 0.5 - PX / 2) * unit), 1 / unit) }
    end

    # How white each pixel of a picture is, 0 to 1.
    def self.ink(name)
      return plain(name) unless PICTURES.key?(name)

      ink = Array.new(PX * PX, 0.0)
      rim = WIDTH * PX / GRID
      strokes(name).each do |mode, wide, paths|
        half = wide / 2.0
        field(paths, half + 1.5, mode != 's').each_with_index do |d, at|
          next if d > half + 0.5

          on = (half - d + 0.5).clamp(0.0, 1.0)
          case mode
          when 'x' then ink[at] *= 1 - on
          when 'o' then ink[at] = (ink[at] * (1 - on) + on) * (1 - (half - rim - d + 0.5).clamp(0.0, 1.0))
          else ink[at] += (1 - ink[at]) * on
          end
        end
      end
      ink
    end

    # What each spell (by number) and each move on the hotbar (by key) is for:
    # attacks, utility, buffs and healing, by the icon color that says so.
    USES = {
      'debuff' => %w[
        301 302 306 309 311 312 316 317 320 335 409 410 412 413 415 417 435 501 502 504 505 510 512 514 516 518 519
        525 530 603 607 609 610 611 615 616 619 630 635 701 702 703 705 706 708 709 710 711 713 715 717 718 719 720
        730 901 903 904 906 907 908 909 910 912 914 915 917 950 1001 1002 1005 1008 1012 1015 1016 1025 1030 1201 1203
        1206 1207 1210 1211 1218 1219 1225 1602 1603 1614 1615 1630 ambush c_bearhug c_berserk c_bullrush
        c_coupdegrace c_cpress c_cutthroat c_dirtkick c_disarm c_dislodge c_divert c_eviscerate c_exsanguinate
        c_eyepoke c_feint c_footstomp c_garrote c_gkick c_hamstring c_haymaker c_headbutt c_kneebash c_leapattack
        c_mblow c_mug c_nosetweak c_sattack c_sbash c_sblow c_scleave c_spunch c_sthieve c_subdue c_sunder c_sweep
        c_swiftkick c_tackle c_templeshot c_throatchop c_trip c_truestrike c_vaultkick f_chastise f_excoriate
        f_silentstrike f_throwpoison s_bash s_charge s_pin s_push s_strike s_throw s_trample w_barrage w_charge
        w_clash w_clobber w_cripple w_cyclone w_dizzyingswing w_flurry w_fury w_gthrusts w_overpower w_pindown
        w_pulverize w_pummel w_radialsweep w_reactiveshot w_reversestrike w_riposte w_spinkick w_thrash w_twinhammer
        w_volley w_wblade w_whirlwind waylay y_bellow y_cry y_growl
      ],
      'stun'   => %w[
        304 305 314 315 325 330 340 402 403 404 405 407 408 416 418 420 511 517 550 604 612 614 617 704 707 714 725
        735 740 750 916 918 920 925 930 1004 1006 1011 1013 1017 1020 1040 1205 1212 1217 1235 1604 1613 1620 1625
        f_dispelmagic f_escapeartist hide
      ],
      'spell'  => %w[
        303 307 310 313 319 401 406 411 414 419 425 430 503 506 507 508 509 513 515 520 535 540 601 602 605 606 608
        613 618 620 625 640 650 712 716 902 905 911 913 919 1003 1007 1009 1010 1014 1018 1019 1035 1202 1204 1208
        1209 1213 1214 1215 1216 1220 1601 1605 1606 1608 1609 1610 1611 1612 1616 1617 1618 1619 1650 a_blessing
        a_casting a_evasion a_fluidity a_reinforcement a_stealth a_support c_asp c_burst c_dervish c_duckandweave
        c_executioner c_flurry c_griffin c_iharmony c_ipower c_kifocus c_krynch c_mongoose c_predator c_retreat
        c_shroud c_slipperymind c_stunman c_surge f_absorbmagic f_mysticstrike f_sidestep f_vanish s_dpresence
        s_mind s_resolve s_riposte s_tortoise y_holler y_shout y_yowlp
      ],
      'alien'  => %w[
        308 318 350 1111 1112 1113 1114 1140 1607 1635 1640
      ]
    }.flat_map { |use, ids| ids.map { |id| [id, use] } }.to_h.freeze

    def self.name_of(id) = (id.to_s.match?(/\A\d/) ? "s#{id}" : id).to_sym

    # Pictures of strokes on a grid of 48.
    PICTURES = {
      ring: ['s2 O 24 24 22.6'],
      hand: ['o6.4 P 14.5 15 17 29 P 21 9 21.6 28 P 27.8 9.5 27 28 P 34 14 31.5 29 P 8 27 12 31 18 37 P 19 30 30 30 29 38 20 38 Z P 24 36 24 43 P 21 37 21 43 P 27 37 27 43', 'x8 P 18 46.5 30 46.5'],
      shield: ['o2.3 P 24 4 30 7.5 40 8 39.5 22 36 33 30 40 24 44 18 40 12 33 8.5 22 8 8 18 7.5 Z'],
      ghost: ['o2.3 S 10 43 10 18 16 7 24 4 32 7 38 18 38 43 33.5 38.5 29 43 24 38.5 19 43 14.5 38.5 Z', 'f E 18.5 19 2.4 3.4 0 E 29.5 19 2.4 3.4 0', 'f E 24 28 2.6 3.6 0'],
      play: ['o2.3 P 10 6 40 24 10 42 Z'],
      keys: ['o2.3 S 6 10 24 9 42 10 44 12 44 36 42 38 24 39 6 38 4 36 4 12 Z', 'f O 12 18 2 O 20 18 2 O 28 18 2 O 36 18 2 O 12 25 2 O 20 25 2 O 28 25 2 O 36 25 2', 's3 P 15 32 33 32']
    }.freeze
  end

  # The Roundtime part's art, drawn white (a tint colors it) into small PNGs
  # the first time: the dial in DIAL_STEPS, the hourglass's frame and its
  # sand in GLASS_STEPS, and a lit and a spent block. Each lit shape
  # carries a soft glow of its own.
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

    def self.names
      (0..DIAL_STEPS).map { |k| dial_name(k) } + (0..GLASS_STEPS).map { |k| sand_name(k) } +
        [glass_name, block_name(true), block_name(false), track_name, lit_name]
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
  end
end
