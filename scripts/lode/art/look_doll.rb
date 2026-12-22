# Your own doll: hair, beard and skin from PROFILE FULL, drawn on the race doll.

# Your own doll: hair, beard and skin from PROFILE FULL drawn on the bald race doll
# (data/lode/looks1, made by temp/hairplan/pack.rb). Plain Ruby, zlib only.
module LodeLookDoll
  VERSION = 1 # bump when the drawing changes: made dolls are cached by it
  HAIR_W = 1.12   # face opening = head width * HAIR_W * tune
  HAIRLINE = 0.42 # hairline at this share of the way from the crown to the eyes (+ tune)
  BEARD = { 'short' => 1.25, 'long' => 1.3, 'braided' => 1.3, 'bushy' => 1.45, 'goatee' => 0.9, 'mustache' => 0.85, 'droop' => 0.9, 'sideburns' => 1.2 }.freeze
  FULL_BEARDS = %w[short long braided bushy].freeze
  DEFAULT_HAIR = [120, 90, 60].freeze
  DEFAULT_SKIN = [232, 200, 176].freeze

  # ---- reading the profile ----------------------------------------------------------------
  module Looks
    module_function

    HAIR = {
      'amber' => [196, 128, 52], 'ash blonde' => [196, 184, 150], 'ash grey' => [150, 148, 142], 'auburn' => [138, 58, 34], 'black' => [34, 30, 30],
      'blond' => [226, 196, 120], 'blonde' => [226, 196, 120], 'blue-black' => [28, 32, 52], 'bright red' => [200, 44, 30], 'brown' => [104, 68, 40],
      'brunette' => [88, 56, 34], 'chestnut' => [120, 62, 34], 'coal black' => [26, 24, 24], 'copper red' => [184, 86, 40], 'dark auburn' => [104, 42, 28],
      'dark blond' => [176, 140, 80], 'dark blonde' => [176, 140, 80], 'dark brown' => [66, 42, 28], 'deep red' => [138, 30, 26], 'dingy grey' => [128, 124, 116],
      'flaxen' => [232, 214, 160], 'ginger' => [204, 104, 46], 'golden' => [218, 170, 72], 'golden blonde' => [228, 186, 96], 'golden brown' => [150, 102, 50],
      'grey' => [150, 150, 150], 'greyish blonde' => [190, 178, 148], 'grey-brown' => [122, 106, 92], 'honey blonde' => [214, 170, 96], 'jet black' => [18, 18, 22],
      'light auburn' => [168, 84, 50], 'light brown' => [146, 104, 66], 'mousy brown' => [130, 110, 84], 'pale amber' => [218, 168, 100], 'pearly white' => [238, 236, 230],
      'platinum' => [232, 228, 214], 'red' => [176, 50, 34], 'reddish blonde' => [210, 146, 90], 'reddish brown' => [124, 60, 38], 'reddish grey' => [150, 116, 106],
      'reddish golden' => [208, 132, 64], 'russet' => [140, 66, 36], 'sandy blonde' => [210, 180, 128], 'silver' => [200, 204, 210], 'silver blonde' => [222, 216, 196],
      'silver-blue' => [176, 192, 214], 'silvery grey' => [184, 186, 190], 'slate grey' => [108, 114, 122], 'steel grey' => [120, 126, 134],
      'strawberry blonde' => [222, 150, 104], 'tawny' => [180, 126, 64], 'titian' => [188, 82, 40], 'white' => [244, 244, 240], 'anthracite black' => [40, 42, 46],
      'basalt-sheened' => [52, 54, 60], 'bourbon brown' => [124, 70, 34], 'bronze' => [164, 112, 56], 'caramel brown' => [164, 108, 56], 'chocolate' => [84, 50, 32],
      'cornsilk blonde' => [240, 220, 168], 'cranberry red' => [150, 30, 50], 'onyx black' => [20, 20, 24], 'ocean blue' => [40, 96, 150], 'pale blonde' => [238, 222, 176],
      'pale green' => [150, 200, 150], 'raven black' => [16, 16, 26], 'salt-and-pepper grey' => [118, 118, 118], 'sand-hued' => [204, 180, 136], 'seafoam-hued' => [130, 200, 176],
      'seashell pink' => [238, 186, 186], 'sky blue' => [130, 180, 230], 'two-toned brown and blonde' => [160, 124, 80], 'white blonde' => [244, 236, 206],
      "wolf's bane purple" => [120, 70, 160], 'ebon' => [22, 20, 22], 'raven' => [16, 16, 26], 'golden-brown' => [150, 102, 50], 'copper' => [184, 96, 46],
      'snow white' => [248, 248, 248], 'iron grey' => [100, 104, 108], 'mahogany' => [100, 40, 30], 'crimson' => [168, 24, 36], 'blue' => [60, 100, 180],
      'green' => [70, 140, 80], 'purple' => [110, 60, 150], 'pink' => [230, 150, 170], 'violet' => [130, 80, 170], 'midnight black' => [18, 18, 30], 'ivory' => [236, 228, 208]
    }.freeze
    HAIR_WORDS = HAIR.keys.sort_by { |k| -k.size }.map { |k| [k, /(?<![a-z])#{Regexp.escape(k)}(?![a-z])/] }.freeze

    # Skin by keyword, most specific first (the game puts a texture word before some: "sun-kissed, light brown").
    SKIN = [
      [/translucen|lily white|milky white|chalky white|pasty white|seashell white|petal-soft, pasty|alabaster/, [238, 222, 210]],
      [/milky-blue|blue.white|blue-grey/, [196, 210, 226]], [/ivory|creamy white|waxen/, [240, 228, 210]],
      [/greyish|ashen|papery|pallid/, [206, 202, 196]], [/jaundiced|yellow|saffron|sallow/, [228, 208, 156]],
      [/ruddy|rosy|reddish-toned|blotchy|splotchy|blistered/, [236, 190, 168]],
      [/ebon|vibrant, black|\bblack\b/, [74, 52, 42]], [/dark brown|wrinkled, dark|vibrant, dark/, [104, 70, 50]],
      [/golden brown|bronze|copper|coppery/, [184, 130, 86]], [/olive/, [204, 170, 124]],
      [/dusky|nut brown|coconut|koa|mocha|reddish brown|\bbrown\b/, [150, 104, 72]],
      [/tanned|tan\b|sun-kissed|leathery|sand-hued|pale golden|golden/, [218, 176, 136]],
      [/freckled|fair|pale|light/, [240, 214, 196]], [/./, [232, 200, 176]]
    ].freeze

    # The shape drawn, from the hair's words: the arrangement first, then length with texture.
    ARRANGED = [[/mohawk|stripe of longer spiky|center of his head/, 'mohawk'], [/spike/, 'spikes'],
                [/two (?:ponytails|pigtails)|pigtail/, 'pigtails'], [/ponytail/, 'ponytail'], [/\bbun\b|chignon|up-?swept|upswept/, 'bun'],
                [/single braid|a braid|single, thick braid/, 'braid'], [/braids|braided|ropy strands|dreadlock/, 'braids'],
                [/bangs|fringe(?! around)/, 'bangs'], [/miasma|tangle|wild|untamed|unkempt|unruly|matted|riotous/, 'wild'],
                [/hairless crown|tonsure/, 'tonsure'], [/shaved at the temples|shaved sides/, 'shaved_sides'], [/swept back/, 'swept_back']].freeze
    LENGTH = [[/very long|waist|hip|knee|floor/, 'vlong'], [/long|mid back|back-length|past (?:her|his) shoulders/, 'long'],
              [/shoulder/, 'shoulder'], [/chin|nape|neck|jaw|ragged|haphazard|uneven/, 'chin'], [/receding|balding|thinning|bald spot/, 'receding'],
              [/cropped|short|pixie|sheared|buzz|close-cut|stubble/, 'short']].freeze
    TEXTURE = [[/curl|ringlet|frizz|corkscrew|kink|coil/, 'curly'], [/wav|tousled|loose|flowing|cascad|tumble/, 'wavy']].freeze
    BEARDS = [[/braided[^,.]*beard/, 'braided'], [/goatee/, 'goatee'], [/sideburn/, 'sideburns'],
              [/(?:tangled|bushy|grizzled|shaggy|thick)[^,.]*beard|mustache and beard/, 'bushy'], [/long[^,.]*beard/, 'long'],
              [/beard|stubble/, 'short'], [/drooping[^,.]*mustache/, 'droop'], [/mustache|moustache/, 'mustache']].freeze

    # The PROFILE lines that describe how one looks (the rest of the profile is left out).
    LINE_RX = /\b(?:You|He|She)\s+ha(?:ve|s)\b[^.]*\b(?:eyes?|skin|complexion|hair|bald|shaven head|beard|goatee|mustache|moustache|sideburns|stubble)\b/i.freeze

    def hair_color(words)
      w = words.downcase
      HAIR_WORDS.find { |_k, rx| w.match?(rx) }&.then { |k, _| HAIR[k] }
    end

    def first(table, text) = table.find { |rx, _| text.match?(rx) }&.last

    # lines: PROFILE output (any order, tags allowed).
    # @return a Hash, keys absent when the game did not say: :hair (shape key, nil when bald), :color,
    #   :skin, :beard, :beard_color; empty when no appearance line was there
    def read(lines)
      out = {}
      text = Array(lines).map { |l| l.to_s.gsub(/<[^>]+>/, '') }.grep(LINE_RX).join(' ').gsub(/\s+/, ' ')
      if text =~ /(?:\bhas|\bhave) (?:a )?bald head|(?:\bhas|\bhave) (?:a )?shaven head|(?:His|Her|Your) bald head/i
        out[:hair] = nil
      elsif (m = text.match(/(?:\bhas|\bhave) ([^.]*?)\bhair\b([^.]*)\./i))
        before = m[1].downcase
        after = m[2].downcase
        all = "#{before} #{after}"
        out[:color] = hair_color(before) || hair_color(after)
        out[:hair] = if before.match?(/\b(?:bald|shaven head)\b/) then nil
                     elsif (a = first(ARRANGED, all)) then a
                     else
                       len = first(LENGTH, before) || first(LENGTH, after) || 'short'
                       tex = first(TEXTURE, all)
                       %w[receding short].include?(len) && tex.nil? ? len : [tex, len].compact.join('_')
                     end
      end
      if (m = text.match(/(?:\bhas|\bhave) ([^.]*?)\beyes? and ([^.]*?)\b(?:skin|complexion)\b/i))
        out[:skin] = first(SKIN, m[2].downcase)
      end
      if (m = text.match(/((?:a |an )?[^.,]*?\b(?:beard|goatee|mustache|moustache|sideburns|stubble)\b)/i))
        out[:beard] = first(BEARDS, m[1].downcase)
        out[:beard_color] = hair_color(m[1])
      end
      out
    end
  end

  # ---- the packed art -----------------------------------------------------------------------
  # A picture: w, h and its planes (Strings, one byte a pixel).
  Pic = Struct.new(:w, :h, :a, :b)

  def self.load(path)
    raw = Zlib::Inflate.inflate(File.binread(path))
    raise "#{path}: not packed art" unless raw.start_with?('LK1')

    w, h = raw[3, 4].unpack('v2')
    n = w * h
    Pic.new(w, h, raw[7, n], raw[7 + n, n])
  end

  # Scales a piece (grey in a, alpha in b) to nw x nh: area average going down, bilinear going up.
  # @return [grey Array, alpha Array] of nw*nh Integers
  def self.scale(pic, nw, nh)
    sw = pic.w; sh = pic.h; g = pic.a; al = pic.b
    og = Array.new(nw * nh, 0); oa = Array.new(nw * nh, 0)
    fx = sw.to_f / nw; fy = sh.to_f / nh
    if fx >= 1 && fy >= 1
      nh.times do |y|
        y0 = (y * fy).floor; y1 = [((y + 1) * fy).ceil, sh].min
        nw.times do |x|
          x0 = (x * fx).floor; x1 = [((x + 1) * fx).ceil, sw].min
          sa = sg = cnt = 0
          (y0...y1).each { |yy| r = yy * sw; (x0...x1).each { |xx| a = al.getbyte(r + xx); sa += a; sg += g.getbyte(r + xx) * a; cnt += 1 } }
          i = y * nw + x
          oa[i] = sa / cnt
          og[i] = sa.positive? ? sg / sa : 0
        end
      end
    else
      nh.times do |y|
        sy = ((y + 0.5) * fy - 0.5).clamp(0, sh - 1); y0 = sy.floor; y1 = [y0 + 1, sh - 1].min; ty = sy - y0
        nw.times do |x|
          sx = ((x + 0.5) * fx - 0.5).clamp(0, sw - 1); x0 = sx.floor; x1 = [x0 + 1, sw - 1].min; tx = sx - x0
          i = y * nw + x
          pa = [[y0, x0, (1 - tx) * (1 - ty)], [y0, x1, tx * (1 - ty)], [y1, x0, (1 - tx) * ty], [y1, x1, tx * ty]]
          sa = sg = 0.0
          pa.each { |yy, xx, wt| a = al.getbyte(yy * sw + xx) * wt; sa += a; sg += g.getbyte(yy * sw + xx) * a }
          oa[i] = sa.round
          og[i] = sa.positive? ? (sg / sa).round : 0
        end
      end
    end
    [og, oa]
  end

  # Which piece draws a shape the art has no picture for.
  def self.piece_key(key, pieces)
    return key if pieces.key?(key)

    tex, len = key.include?('_') ? key.split('_', 2) : [nil, key]
    len = 'long' if len == 'vlong' && !pieces.key?("#{tex}_vlong")
    [[tex, len].compact.join('_'), len, 'short'].find { |k| pieces.key?(k) }
  end

  # ---- drawing ---------------------------------------------------------------------------------
  # dir: the packed art; doll: 'human_m'...; look: from Looks.read; bw: black and white.
  # @return { png: String, size: [w, h], box: [x1, y1, x2, y2] (the doll's own place in the picture) }
  def self.draw(dir, doll, look, bw: false)
    meta = (@meta ||= {})[dir] ||= JSON.parse(File.read(File.join(dir, 'looks.json')))
    m = meta['dolls'].fetch(doll)
    pieces = meta['pieces']; tune = meta['tune']
    body = load(File.join(dir, "#{doll}.bin"))
    fw = body.w; fh = body.h
    hh = m['neck']; hw = m['head_w']; mid = m['mid']; eye = m['eye'].round; mouth = m['mouth'].round
    mx = (fw * 0.35).round; my = (hh * 0.6).round
    cw = fw + 2 * mx; ch = fh + my
    n = cw * ch
    cr = Array.new(n, 0); cg = Array.new(n, 0); cb = Array.new(n, 0); ca = Array.new(n, 0)
    # source-over onto the canvas
    put = lambda do |x, y, r, g, b, a|
      return if a <= 0 || x.negative? || y.negative? || x >= cw || y >= ch

      i = y * cw + x
      da = ca[i] * (255 - a) / 255
      oa = a + da
      cr[i] = (r * a + cr[i] * da) / oa; cg[i] = (g * a + cg[i] * da) / oa; cb[i] = (b * a + cb[i] * da) / oa
      ca[i] = oa
    end
    sk = bw ? [255, 255, 255] : (look[:skin] || DEFAULT_SKIN)
    fh.times do |y|
      fw.times do |x|
        a = body.a.getbyte(y * fw + x)
        next if a.zero?

        c = body.b.getbyte(y * fw + x) > 127 ? sk : [255, 255, 255]
        put.(mx + x, my + y, c[0], c[1], c[2], a)
      end
    end
    fwm = [m['face_w'], hw * 1.1].min
    eye_half = (hw * 0.36).round
    outline_r = [(2.0 * ch / 420).round, 1].max
    # key: piece; target_w/ref_w: first scale; (ax, ay) on the canvas meets (px_x, px_y) on the piece;
    # clear: [rows, half width] kept free of hair across the face, the piece widening until they are
    piece = lambda do |key, target_w, ref_w, ax, ay, px_x, px_y, col, clear = nil|
      pic = load(File.join(dir, "hair_#{key}.bin"))
      s = target_w.to_f / ref_w
      pg = pa = nw = nh = ox = oy = nil
      14.times do
        nw = (pic.w * s).round; nh = (pic.h * s).round
        pg, pa = scale(pic, nw, nh)
        ox = (ax - px_x * s).round; oy = (ay - px_y * s).round
        break unless clear

        hit = clear.any? do |rows, hx|
          rows.any? do |y|
            py = y - oy
            next false unless py.between?(0, nh - 1)

            ((ax - hx).round..(ax + hx).round).any? { |x| (qx = x - ox).between?(0, nw - 1) && pa[py * nw + qx] > 60 }
          end
        end
        break unless hit

        s *= 1.06
      end
      hi = bw ? [255, 255, 255] : col
      lo = bw ? [0, 0, 0] : col.map { |v| (v * 0.38).round }
      unless bw # a thin light edge so dark hair still shows on a dark window
        edge = col.map { |v| (v + (255 - v) * 0.55).round }
        r = outline_r
        ring = [[-r, 0], [r, 0], [0, -r], [0, r], [-r, -r], [r, r], [-r, r], [r, -r]]
        nh.times { |y| nw.times { |x| next if pa[y * nw + x] < 128; ring.each { |dx, dy| put.(ox + x + dx, oy + y + dy, edge[0], edge[1], edge[2], 255) } } }
      end
      nh.times do |y|
        nw.times do |x|
          a = pa[y * nw + x]
          next if a.zero?

          g = pg[y * nw + x]
          put.(ox + x, oy + y, (lo[0] * (255 - g) + hi[0] * g) / 255, (lo[1] * (255 - g) + hi[1] * g) / 255, (lo[2] * (255 - g) + hi[2] * g) / 255, a)
        end
      end
      [pa, ox, oy, nw, nh, lo]
    end
    if look[:beard] && pieces.key?("b_#{look[:beard]}")
      k = "b_#{look[:beard]}"; pm = pieces[k]; t = tune[k] || [1, 0]
      col = look[:beard_color] || look[:color] || DEFAULT_HAIR
      if look[:beard] == 'sideburns' # the gap between the two sides fits the face
        piece.(k, [fwm, m['face_w'] * 0.95].max * 1.05 * t[0], pm['ow'], mx + mid, my + eye - (mouth - eye) * (0.5 - t[1]), pm['xc'], 4, col)
      else
        bp = load(File.join(dir, "hair_#{k}.bin"))
        mt = (0...bp.h).find { |y| bp.b.getbyte(y * bp.w + pm['xc']) > 128 } || 4 # the mustache top, in the middle
        ay = my + eye + (mouth - eye) * (0.62 + t[1]) # the nose bottom
        w = fwm * BEARD[look[:beard]] * t[0]
        if FULL_BEARDS.include?(look[:beard]) && mt > 20 # the sideburn tops reach the eye line, not above it
          sh = (ay - my - eye) / (mt - 4).to_f
          w = [[sh * (pm['size'][0] - 8), fwm * 1.0].max, fwm * 1.4].min * t[0]
        end
        piece.(k, w, pm['size'][0] - 8, mx + mid, ay, pm['xc'], mt, col)
      end
    end
    if look[:hair] && (key = piece_key(look[:hair], pieces))
      pm = pieces[key]; t = tune[key] || [1, 0]
      hp, hx, hy, hnw, hnh, hlo = piece.(key, hw * HAIR_W * t[0], pm['ow'], mx + mid, my + eye * (HAIRLINE + t[1]), pm['xc'], pm['yo'],
                                         look[:color] || DEFAULT_HAIR,
                                         [[((my + eye - 2)..(my + eye + 3)), eye_half], [((my + eye + 3)..(my + mouth + 2)), fwm * 0.3]])
      fill_gaps(hp, hx, hy, hnw, hnh, hlo, body, mx, my, cw, ch, cr, cg, cb, ca, hw, eye, mouth)
    end
    { png: png(cw, ch, cr, cg, cb, ca), size: [cw, ch], box: [mx, my, mx + fw, my + fh] }
  end

  # Short black gaps between the hair and the head get the hair's dark under-colour, so the hair
  # sits behind the head instead of floating beside it: around the face only, narrower down the cheek.
  def self.fill_gaps(hp, hx, hy, hnw, hnh, hlo, body, mx, my, cw, ch, cr, cg, cb, ca, hw, eye, mouth)
    fw = body.w; fh = body.h
    hair_at = ->(x, y) { (py = y - hy).between?(0, hnh - 1) && (qx = x - hx).between?(0, hnw - 1) && hp[py * hnw + qx] > 60 }
    doll_at = ->(x, y) { (py = y - my).between?(0, [fh, ch - my].min - 1) && (qx = x - mx).between?(0, fw - 1) && body.a.getbyte(py * fw + qx) > 60 }
    solid = ->(x, y) { hair_at.(x, y) || doll_at.(x, y) }
    gmax = (hw * 0.2).round
    y0 = [hy, 0].max; y1 = [hy + hnh, ch, my + mouth].min - 1
    gap_ok = ->(y, n) { y < my + eye || n <= gmax * (my + mouth - y) / (mouth - eye).to_f }
    fill = {}
    (y0..y1).each do |y| # across
      x = [hx, 0].max
      while x < [hx + hnw, cw].min
        if solid.(x, y) then x += 1; next end

        s0 = x
        x += 1 while x < cw && !solid.(x, y)
        next unless s0.positive? && x < cw && x - s0 <= gmax && gap_ok.(y, x - s0)

        l = hair_at.(s0 - 1, y); r = hair_at.(x, y)
        (s0...x).each { |q| fill[y * cw + q] = true } if (l || r) && (l || doll_at.(s0 - 1, y)) && (r || doll_at.(x, y))
      end
    end
    ([hx, 0].max...[hx + hnw, cw].min).each do |x| # up and down
      y = y0
      while y <= y1
        if solid.(x, y) then y += 1; next end

        s0 = y
        y += 1 while y < ch && !solid.(x, y)
        next unless s0.positive? && y < ch && y - s0 <= gmax && gap_ok.(y - 1, 0)

        u = hair_at.(x, s0 - 1); d = hair_at.(x, y)
        (s0...y).each { |q| fill[q * cw + x] = true } if (u || d) && (u || doll_at.(x, s0 - 1)) && (d || doll_at.(x, y))
      end
    end
    fill.each_key { |i| cr[i], cg[i], cb[i] = hlo; ca[i] = 255 }
  end

  def self.png(w, h, cr, cg, cb, ca)
    raw = String.new(capacity: (w * 4 + 1) * h, encoding: Encoding::BINARY)
    h.times do |y|
      raw << "\0"
      o = y * w
      w.times { |x| i = o + x; raw << cr[i].chr << cg[i].chr << cb[i].chr << ca[i].chr }
    end
    chunk = ->(t, d) { [d.bytesize].pack('N') + t + d + [Zlib.crc32(t + d)].pack('N') }
    [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A].pack("C*") + chunk.('IHDR', [w, h, 8, 6, 0, 0, 0].pack('NNCCCCC')) +
      chunk.('IDAT', Zlib::Deflate.deflate(raw, 6)) + chunk.('IEND', ''.b)
  end
end
