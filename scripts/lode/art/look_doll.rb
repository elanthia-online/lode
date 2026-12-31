# The race dolls: a bald painted body with its skin and clothes colored, and the hair and beard
# from PROFILE FULL drawn on it (pictures/looks: the art and its measures). Plain Ruby, zlib only.
module LodeLookDoll
  VERSION = 3 # bump when the drawing changes: made dolls are cached by it
  ART = File.expand_path('../pictures/looks', __dir__)
  HAIR_W = 1.04 # the head a hair picture was measured on, against the doll's
  CHIN = 1.2    # head widths from the crown to the chin: hair is made longer or shorter below it
  STRETCH = (0.5..2.7).freeze
  EYES = 0.68   # head widths from the crown to the eyes, on the head the pictures were measured on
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
      'green' => [70, 140, 80], 'purple' => [110, 60, 150], 'pink' => [230, 150, 170], 'violet' => [130, 80, 170], 'midnight black' => [18, 18, 30], 'ivory' => [236, 228, 208],
      'absinthe green' => [150, 190, 70], 'argent' => [214, 218, 224], 'dirty blonde' => [178, 150, 98], 'dirty blond' => [178, 150, 98], 'flax' => [222, 206, 160], 'auburn blonde' => [196, 122, 74],
      'azurite blue' => [44, 92, 176], 'birchbark beige' => [214, 198, 168], 'blued purple' => [88, 70, 160], 'bluerock-hued' => [96, 116, 140], 'bone white' => [236, 230, 212],
      'bronze-colored' => [164, 112, 56], 'umber' => [98, 66, 44], 'burnt umber' => [120, 60, 36], 'cerulean' => [52, 130, 190], 'cerulean-marbled grey' => [120, 146, 168], 'cloudberry pink' => [232, 140, 120],
      'coppery flaxen' => [216, 160, 96], 'cream-colored' => [240, 228, 196], 'henna red' => [140, 52, 30], 'dusty rosewood' => [140, 86, 82], 'ebon-hazed purple' => [70, 44, 96], 'ebony' => [30, 26, 26],
      'wine-hued' => [96, 28, 52], 'emerald green' => [30, 134, 80], 'fern green' => [92, 140, 70], 'golden saffron' => [232, 164, 44], 'green-tinted black' => [26, 42, 32], 'hellebore red' => [134, 32, 54],
      'honey-hued' => [214, 160, 80], 'mahogany brown' => [100, 46, 32], 'mahogany-tinged blonde' => [190, 130, 86], 'magenta' => [190, 40, 130], 'midnight indigo' => [36, 32, 78], 'indigo' => [70, 58, 150],
      'mist-silvered lilac' => [190, 176, 208], 'lilac' => [184, 156, 210], 'muted pink' => [206, 150, 158], 'obsidian blue' => [28, 34, 60], 'obsidian-hued' => [24, 24, 30], 'poppy-hued' => [226, 88, 36],
      'wheaten' => [220, 192, 132], 'wheat blonde' => [220, 188, 122], 'peridot-hued' => [176, 196, 120], 'amethyst-colored' => [140, 96, 184], 'purple-toned crimson' => [134, 26, 70], 'raven-hued' => [16, 16, 26],
      'rosy pink' => [230, 130, 150], 'rose red' => [190, 40, 62], 'ruby red' => [160, 20, 44], 'sienna' => [150, 82, 48], 'taupe' => [138, 122, 108], 'olive-brown' => [110, 98, 58], 'starflower gold' => [240, 200, 84],
      'straw-colored' => [224, 200, 128], 'yellow-toned' => [222, 130, 50], 'yellow' => [240, 206, 70], 'twilight blue' => [54, 62, 116], 'orange' => [226, 118, 34], 'tar black' => [20, 18, 18], 'sloe-hued' => [38, 34, 56],
      'sable' => [44, 32, 28], 'sable black' => [28, 24, 24], 'alabaster-hued' => [240, 234, 224], 'scarlet' => [206, 34, 34], 'sanguine' => [140, 20, 28], 'sanguine-tinted ebony' => [62, 20, 24],
      'salt and pepper grey' => [118, 118, 118], 'gold' => [226, 180, 74], 'mottled gold' => [204, 162, 76], 'piceous' => [28, 24, 22], 'mud brown' => [92, 70, 48], 'red-orange' => [218, 78, 34], 'wyrmwood-hued' => [140, 150, 120],
      'dusky blonde' => [180, 148, 100], 'golden-toned' => [196, 142, 62], 'dun' => [160, 136, 100], 'pale silver' => [218, 222, 228], 'silvery blonde' => [222, 216, 196], 'blood red' => [130, 14, 20], 'madder' => [166, 44, 50],
      'pale moss green' => [168, 184, 130], 'brackish green' => [94, 108, 74], 'ebonwood-hued' => [48, 36, 32], 'powder white-hued' => [244, 244, 244], 'umber-hued' => [98, 66, 44], 'argent-white' => [232, 234, 238],
      'blackish blue' => [26, 34, 60], 'vivid blue' => [36, 96, 220], 'teal' => [36, 128, 130], 'dark teal' => [22, 84, 90], 'ultramarine' => [44, 56, 160], 'turquoise' => [64, 190, 190], 'apricot-hued' => [238, 176, 120],
      'evergreen' => [36, 92, 60], 'strawberry' => [222, 120, 90], 'charcoal black' => [36, 36, 38], 'ale-hued' => [150, 92, 40], 'dark ale-hued' => [104, 62, 32], 'viridian' => [40, 120, 96]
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

    BEARDS = [[/braided[^,.]*beard/, 'braided'], [/goatee/, 'goatee'], [/sideburn/, 'sideburns'],
              [/(?:tangled|bushy|grizzled|shaggy|thick)[^,.]*beard|mo?ustache and [^,.]*beard/, 'bushy'], [/long[^,.]*beard/, 'long'],
              [/beard|stubble/, 'short'], [/drooping[^,.]*mustache/, 'droop'], [/mustache|moustache/, 'mustache']].freeze

    # The PROFILE lines that describe how one looks (the rest of the profile is left out).
    LINE_RX = /\b(?:You|He|She)\s+ha(?:ve|s)\b[^.]*\b(?:eyes?|skin|complexion|hair|bald|shaven head|beard|goatee|mustache|moustache|sideburns|stubble)\b/i.freeze

    # The color named last, right before "hair" ("crimson-tipped ocean blue"); of two that end there, the longer.
    def hair_color(words)
      w = words.downcase
      HAIR_WORDS.filter_map { |k, rx| (at = w.rindex(rx)) && [at + k.size, k.size, k] }.max&.then { |_, _, k| HAIR[k] }
    end

    # What stands before and after the word hair, in the sentence about it (not a tuft in the ears, a hairpin).
    def hair_words(text)
      text.scan(/(?:\bhas|\bhave) [^.]*\./i).filter_map { |t| t.match(/\A\w+ ([^.]*?)\bhair\b(?! ?pin)([^.]*)\./i) }.find { |m| !m[1].match?(/\b(?:face|nose|eyes?|ears?)\b(?![ -]length)/i) }
    end

    def first(table, text) = table.find { |rx, _| text.match?(rx) }&.last

    # lines: PROFILE output (any order, tags allowed).
    # @return a Hash, keys absent when the game did not say: :hair (picture, nil when bald) with the rest
    #   of Hair.read, :color, :skin, :beard, :beard_color; empty when no appearance line was there
    def read(lines)
      out = {}
      text = Array(lines).map { |l| l.to_s.gsub(/<[^>]+>/, '') }.grep(LINE_RX).join(' ').gsub(/\s+/, ' ')
      if text =~ /(?:\bhas|\bhave) (?:a )?bald head|(?:His|Her|Your) bald head/i
        out[:hair] = nil
      elsif (m = hair_words(text))
        before = m[1].downcase
        after = m[2].downcase
        out[:color] = hair_color(before) || hair_color(after[/\A (?:of|the color of) [^,]*/].to_s)
        out[:hair] = nil
        out.merge!(Hair.read(m[1], m[2], LodeLookDoll.hair_sizes)) unless before.match?(/\bbald\b(?!ing)/)
      elsif text.match?(/(?:\bhas|\bhave) (?:a )?shaven head/i)
        out[:hair] = 'c_shaven_head'
      end
      if (m = text.match(/(?:\bhas|\bhave) ([^.]*?)\beyes? and ([^.]*?)\b(?:skin|complexion)\b/i))
        out[:skin] = first(SKIN, m[2].downcase)
      end
      if (m = text.match(/((?:a |an )?[^.,]*?\b(?:mo?ustache and (?:[\w-]+,? ){0,4}beard|beard|goatee|mustache|moustache|sideburns|stubble)\b)/i))
        out[:beard] = first(BEARDS, m[1].downcase)
        out[:beard_color] = hair_color(m[1])
      end
      out
    end
  end

  # ---- the pictures ---------------------------------------------------------------------------
  # A piece: w, h and its planes, brightness and alpha (Strings, one byte a pixel).
  Pic = Struct.new(:w, :h, :a, :b)

  # A palette PNG without row filters, as every picture in pictures/looks is.
  # @return [w, h, String of palette numbers, Array of [r, g, b, a]]
  def self.read_png(path)
    png = File.binread(path)
    at = 8
    parts = Hash.new { |h, k| h[k] = ''.b }
    while at < png.bytesize
      size = png.byteslice(at, 4).unpack1('N')
      parts[png.byteslice(at + 4, 4)] << png.byteslice(at + 8, size)
      at += size + 12
    end
    w, h, bits, kind = parts['IHDR'].unpack('NNCC')
    raise "#{path}: not a palette picture" unless bits == 8 && kind == 3

    rows = Zlib::Inflate.inflate(parts['IDAT'])
    alphas = parts['tRNS'].bytes
    dots = String.new(capacity: w * h, encoding: Encoding::BINARY)
    h.times do |y|
      raise "#{path}: filtered rows" unless rows.getbyte(y * (w + 1)).zero?

      dots << rows.byteslice(y * (w + 1) + 1, w)
    end
    [w, h, dots, parts['PLTE'].bytes.each_slice(3).each_with_index.map { |rgb, i| rgb + [alphas[i] || 255] }]
  end

  def self.piece(path)
    w, h, dots, colors = read_png(path)
    bright = colors.map(&:first).pack('C*').ljust(256, "\0")
    alpha = colors.map(&:last).pack('C*').ljust(256, "\0")
    out = [String.new(capacity: w * h, encoding: Encoding::BINARY), String.new(capacity: w * h, encoding: Encoding::BINARY)]
    dots.each_byte { |i| out[0] << bright.getbyte(i); out[1] << alpha.getbyte(i) }
    Pic.new(w, h, *out)
  end

  def self.light(rgb) = rgb[0] * 0.3 + rgb[1] * 0.55 + rgb[2] * 0.15

  # A body color in this skin and these clothes. The skin is painted tan and the clothes white; the
  # ink, the eyes and the teeth keep their own color (face: no clothes there), and so do wings.
  def self.body_color(rgb, skin, clothes, face)
    r, g, b = rgb
    most = rgb.max
    cloth = clothes && !face
    # The cream edges of the clothes are yellower than their folds, but never as red as skin.
    if most > 40 && r >= g && r - b > [14, r * 0.22].max && !(cloth && g > r * 0.86)
      tint(skin, light(rgb) / 190.0)
    elsif cloth && most > 40 && (most - rgb.min < 60 || r >= g) && g - r < 9
      tint(clothes, light(rgb) / 236.0)
    else
      rgb
    end
  end

  def self.tint(rgb, by) = rgb.map { |v| (v * by).round.clamp(0, 255) }

  INK = 9
  # A hair color for every brightness its pictures have: ink, shadow, the color itself, highlight.
  # Very dark hair is lifted a little, so its locks still show.
  def self.hair_shades(rgb)
    lift = [46 - light(rgb), 0].max
    rgb = rgb.map { |v| v + lift }
    Array.new(256) do |g|
      if g <= 188 then rgb.map { |v| (INK + (v - INK) * (g / 188.0)).round.clamp(0, 255) }
      else rgb.map { |v| (v + (255 - v) * 0.3 * (g - 188) / 48.0).round.clamp(0, 255) }
      end
    end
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

  def self.meta(dir) = (@meta ||= {})[dir] ||= JSON.parse(File.read(File.join(dir, 'looks.json')))

  # How far down each hair picture reaches, in head widths below the crown.
  def self.hair_sizes = @hair_sizes ||= meta(ART)['hair'].transform_values { |m| hair_size(m) }
  def self.hair_size(m) = (m['size'][1] - m['yc']) / m['hw'].to_f

  # A picture with the part below row from made by times as long.
  def self.longer(pic, from, by)
    rows = (0...(from + ((pic.h - from) * by)).round).map { |y| y < from ? y : [(from + ((y - from + 0.5) / by)).floor, pic.h - 1].min }
    Pic.new(pic.w, rows.size, *[pic.a, pic.b].map { |plane| rows.map { |y| plane.byteslice(y * pic.w, pic.w) }.join })
  end

  # How much longer to make a picture so it ends where hair of this length does on this doll
  # (squash: how much lower its face is than the one the pictures were measured on).
  def self.hair_stretch(key, m, doll, height, length, squash)
    how, share = Hair::LENGTHS[length]&.last
    size = hair_size(m)
    return 1.0 if how.nil? || size < CHIN + 0.1 || Hair::UP.include?(key)

    ends = how == :face ? doll['eye'] + ((doll['neck'] - doll['eye']) * share) : doll['neck'] + (((height * 0.985) - doll['neck']) * share)
    want = ends / (doll['head_w'] * HAIR_W * squash)
    want > CHIN + 0.05 ? ((want - CHIN) / (size - CHIN)).clamp(STRETCH) : 1.0
  end

  # A part's color: its own, or the hair's made lighter (above 0) or darker.
  def self.part_color(color, hair)
    return color if color.is_a?(Array)

    hair.zip([250, 236, 204]).map { |v, light| (color.positive? ? v + ((light - v) * color) : v * (1 + color)).round }
  end

  # Where a colored part lies on hair it was not drawn on: at the same place on the head, and as far
  # down as this hair goes. u, v: head widths beside and below the crown; ends: of the hair.
  # @return [Integer] 0..255
  def self.part_at(key, mask, m, u, v, ends)
    if Hair::TIPS.include?(key)
      edge = [ends - 0.55, 0.75].max + (0.09 * Math.sin(u * 23))
      return ((v - edge) * 1400).clamp(0, 255).round
    end
    own = hair_size(m)
    if own > 1.6
      v = ends > 1.6 ? (v > CHIN ? CHIN + ((v - CHIN) * (own - CHIN) / (ends - CHIN)) : v) : v * own / ends
    end
    x = ((u * m['hw']) + m['xc']).round
    y = ((v * m['hw']) + m['yc']).round
    sum = 0
    [[0, 0], [1, 0], [0, 1], [1, 1]].each do |a, b|
      sum += mask.b.getbyte(((y + b) * mask.w) + x + a) if (x + a).between?(0, mask.w - 1) && (y + b).between?(0, mask.h - 1)
    end
    sum / 4
  end

  # ---- drawing ---------------------------------------------------------------------------------
  # dir: the pictures; doll: 'human_m'...; look: from Looks.read; bw: in grayscale;
  # clothes: [r, g, b], or nil for white.
  # @return { png: String, size: [w, h], box: [x1, y1, x2, y2] (the doll's own place in the picture),
  #   top: the first row with anything on it (hair stands above the head) }
  def self.draw(dir, doll, look, bw: false, clothes: nil)
    meta = meta(dir)
    m = meta['dolls'].fetch(doll)
    pieces = meta['pieces']; tune = meta['tune']
    fw, fh, dots, colors = read_png(File.join(dir, 'bodies', "#{doll}.png"))
    alphas = colors.map(&:last)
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
    skin = look[:skin] || DEFAULT_SKIN
    face, below = [true, false].map { |f| colors.map { |c| body_color(c.first(3), skin, clothes, f) } }
    fh.times do |y|
      row = y < hh ? face : below
      fw.times do |x|
        i = dots.getbyte(y * fw + x)
        put.(mx + x, my + y, *row[i], alphas[i])
      end
    end
    fwm = [m['face_w'], hw * 1.1].min
    # key: the beard; target_w/ref_w: its scale; (ax, ay) on the canvas meets (px_x, px_y) on the piece
    draw_piece = lambda do |key, target_w, ref_w, ax, ay, px_x, px_y, col|
      pic = piece(File.join(dir, 'hair', "#{key}.png"))
      s = target_w.to_f / ref_w
      nw = (pic.w * s).round; nh = (pic.h * s).round
      pg, pa = scale(pic, nw, nh)
      ox = (ax - px_x * s).round; oy = (ay - px_y * s).round
      shades = hair_shades(col)
      nh.times do |y|
        nw.times do |x|
          a = pa[y * nw + x]
          put.(ox + x, oy + y, *shades[pg[y * nw + x]], a) unless a.zero?
        end
      end
    end
    if look[:beard] && pieces.key?("b_#{look[:beard]}")
      k = "b_#{look[:beard]}"; pm = pieces[k]; t = tune[k] || [1, 0]
      col = look[:beard_color] || look[:color] || DEFAULT_HAIR
      if look[:beard] == 'sideburns' # the gap between the two sides fits the face
        draw_piece.(k, [fwm, m['face_w'] * 0.95].max * 1.05 * t[0], pm['ow'], mx + mid, my + eye - (mouth - eye) * (0.5 - t[1]), pm['xc'], 4, col)
      else
        bp = piece(File.join(dir, 'hair', "#{k}.png"))
        mt = (0...bp.h).find { |y| bp.b.getbyte(y * bp.w + pm['xc']) > 128 } || 4 # the mustache top, in the middle
        ay = my + eye + (mouth - eye) * (0.62 + t[1]) # the nose bottom
        w = fwm * BEARD[look[:beard]] * t[0]
        if FULL_BEARDS.include?(look[:beard]) && mt > 20 # the sideburn tops reach the eye line, not above it
          sh = (ay - my - eye) / (mt - 4).to_f
          w = [[sh * (pm['size'][0] - 8), fwm * 1.0].max, fwm * 1.4].min * t[0]
        end
        draw_piece.(k, w, pm['size'][0] - 8, mx + mid, ay, pm['xc'], mt, col)
      end
    end
    color = look[:color] || DEFAULT_HAIR
    # key: the hair's picture; parts: [[picture, color], ...] on it; only: a mask, to draw no more than that part
    draw_hair = lambda do |key, parts, only = nil|
      pm = meta['hair'][key] or next
      unit = hw * HAIR_W
      s = unit / pm['hw']
      low = (eye / (unit * EYES)).clamp(0.75, 1.1) # a dwarf's eyes are nearer the crown than an elf's
      by = only ? 1.0 : hair_stretch(key, pm, m, fh, look[:length], low)
      fit = lambda do |pic|
        pic = longer(pic, (pm['yc'] + (CHIN * pm['hw'])).round, by) unless (by - 1.0).abs < 1e-6
        [pic, *scale(pic, (pic.w * s).round, (pic.h * s * low).round)]
      end
      pic, pg, pa = fit.(piece(File.join(dir, 'hair', "#{key}.png")))
      nw = (pic.w * s).round; nh = (pic.h * s * low).round
      ox = (mx + mid - (pm['xc'] * s)).round; oy = (my - (pm['yc'] * s * low)).round
      ends = (nh + oy - my) / (unit * low)
      shades = hair_shades(only ? part_color(parts[0][1], color) : color)
      over = fit.(piece(File.join(dir, 'accents', "#{key}.png")))[2] if only
      colored = (only ? [] : parts).filter_map do |part, c|
        part = Hair::LONG_PART.fetch(part, part) if part != key && ends > 1.6
        am = meta['hair'][part] or next
        mask = piece(File.join(dir, 'accents', "#{part}.png"))
        [part, am, mask, (fit.(mask)[2] if part == key), hair_shades(part_color(c, color))]
      end
      nh.times do |y|
        nw.times do |x|
          i = (y * nw) + x
          a = over ? [pa[i], over[i]].min : pa[i]
          next if a.zero?

          rgb = shades[pg[i]]
          colored.each do |part, am, mask, own, tones|
            k = own ? own[i] : part_at(part, mask, am, (ox + x - mx - mid) / unit, (oy + y - my) / (unit * low), ends)
            k /= 2 if Hair::SUBTLE.include?(part)
            rgb = rgb.zip(tones[pg[i]]).map { |from, to| from + ((to - from) * k / 255) } if k.positive?
          end
          put.(ox + x, oy + y, *rgb, a)
        end
      end
      fill_gaps(key == 'c_tonsured', ends > 1.45, put, [pa, ox, oy, nw, nh], [fw, fh, dots, alphas, cw], my, mx + mid, hw, eye, shades[70], tint(skin, 0.94)) unless only
    end
    if look[:hair]
      tufts, parts = (look[:parts] || []).partition { |k, _| Hair::TUFTS.include?(k) && k != look[:hair] }
      draw_hair.(look[:under], parts) if look[:under]
      draw_hair.(look[:hair], parts)
      tufts << ['q_long_ear_tufts', color] if look[:tufts]
      tufts.each { |k, c| draw_hair.(k, [[k, c]], true) }
    end
    gray(cr, cg, cb) if bw
    { png: png(cw, ch, cr, cg, cb, ca), size: [cw, ch], box: [mx, my, mx + fw, my + fh],
      top: ca.index(&:positive?) / cw }
  end

  # The gaps between the hair and the head get the hair's shadow color, so the hair goes behind the
  # head instead of floating beside it: under hair, between a lock and the head, and closed below
  # (the ear) unless the hair is long, which shows behind the neck. A tonsure's bald spot is skin.
  def self.fill_gaps(tonsure, back, put, piece, body, my, mid, hw, eye, hair, skin)
    hp, hx, hy, hnw, hnh = piece
    fw, fh, dots, alphas = body
    cw = body[4]
    mx = (cw - fw) / 2
    top = [hy, 0].max
    low = [hy + hnh, my + fh * 0.3].min.to_i
    # 1 hair, 2 the doll, 0 nothing
    kind = lambda do |x, y|
      py = y - hy; qx = x - hx
      next 1 if py.between?(0, hnh - 1) && qx.between?(0, hnw - 1) && hp[py * hnw + qx] > 60

      py = y - my; qx = x - mx
      py.between?(0, fh - 1) && qx.between?(0, fw - 1) && alphas[dots.getbyte(py * fw + qx)] > 60 ? 2 : 0
    end
    x0 = [hx, 1].max; x1 = [hx + hnw, cw - 1].min - 1
    # What is above each place (hair or not), and how far the next thing below is.
    near = (hw * 0.4).round
    open = {}
    (x0..x1).each do |x|
      under = false
      run = []
      (top...low).each do |y|
        k = kind.(x, y)
        if k.zero? then run << y if under
        else
          under ||= k == 1
          run.each { |q| open[q * cw + x] = run.size <= near && q < my + eye + near }
          run = []
        end
      end
      run.each { |q| open[q * cw + x] = false }
    end
    inside = ((mid - hw * 0.62).round..(mid + hw * 0.62).round)
    (top...low).each do |y|
      x = x0
      while x <= x1
        (x += 1; next) unless kind.(x, y).zero?

        from = x
        x += 1 while x <= x1 && kind.(x, y).zero?
        sides = [kind.(from - 1, y), x > x1 ? 0 : kind.(x, y)].sort
        next if sides[0].zero? || sides == [2, 2]
        next if sides == [1, 2] && x - from > hw * 0.6

        (from...x).each do |q|
          closed = open[y * cw + q]
          next if closed.nil?
          next unless sides == [1, 2] ? back || closed : inside.cover?(q)

          put.(q, y, *(tonsure ? skin : hair), 255)
        end
      end
    end
  end

  # The same picture in grays, the darkest skins and hair a little lighter so they stay clear.
  def self.gray(cr, cg, cb)
    cr.each_index do |i|
      v = light([cr[i], cg[i], cb[i]])
      v = ((v / 255.0)**0.85 * 255).round if v > 20
      cr[i] = cg[i] = cb[i] = v.round
    end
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
