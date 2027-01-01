# The room's hazards, large and faded in the story's bottom right corner,
# behind its words. They are there while no module shows them (HAZARDS, or
# BATTLE when chosen); with one, only when told so too.

module Lode
  # The pictures: pictures/hazards/<name>.png, named as in HAZARD_ART. One that
  # is not there yet falls back to the small one of the HAZARDS window, then to
  # the warning sign.
  HAZARD_CORNER_MOST = 3 # side by side; the rest are a number
  HAZARD_CORNER_SIZE = [60, 400].freeze # pixels
  HAZARD_CORNER_STRENGTH = [1, 100].freeze # percent
  HAZARD_CORNER_EDGE = 18 # clear of the story's scroll bar

  # auto: while neither HAZARDS nor BATTLE shows them; both: beside those too.
  HAZARD_CORNER_MODES = { 'auto' => 'When no module shows them (HAZARDS, or BATTLE)', 'both' => 'Always, in the story and the modules', 'off' => 'Never' }.freeze

  def self.hazard_corner_mode = HAZARD_CORNER_MODES.key?(settings['story-hazards'].to_s) ? settings['story-hazards'].to_s : 'auto'

  # The HAZARDS module's right-click menu.
  def self.hazard_both_set(on)
    settings['story-hazards'] = on ? 'both' : 'auto'
    save_settings
  end

  def self.hazard_names_set(on)
    settings['story-hazard-names'] = on ? true : false
    save_settings
  end

  # Its test: every picture at once, by name, in HAZARDS, and in
  # the story when the room's would show there, until it is switched off or this
  # many seconds are up. Not saved.
  HAZARD_TEST_SECONDS = 60

  def self.hazard_test_set(on) = @hazard_test = on ? Time.now + HAZARD_TEST_SECONDS : nil
  def self.hazard_test? = @hazard_test && Time.now < @hazard_test ? true : false

  # @return [Hash]
  def self.hazard_corner_state
    { mode: hazard_corner_mode, test: hazard_test?, names: settings['story-hazard-names'] != false, size: (settings['story-hazard-size'] || 180).to_i.clamp(*HAZARD_CORNER_SIZE),
      strength: (settings['story-hazard-strength'] || 50).to_i.clamp(*HAZARD_CORNER_STRENGTH) }
  end

  # The pictures that suit a hazard, the closest first.
  def self.hazard_arts(name) = HAZARD_ART.select { |rx, _| name.downcase.match?(rx) }.map(&:last)

  # The first of them there is a large one of, else the small one.
  def self.hazard_corner_image(src, arts)
    art = arts.find { |a| Pictures.have?('hazards', a) }
    return { src: Pictures.url(src, 'hazards', art, gray: mono?) } if art

    StatusArt.image(src, StatusArt.pick('hazard.hazard', slug: arts.find { |a| Pictures.have?('status', a) }))
  end

  # The test's pictures, and what it calls each.
  def self.hazard_test_arts = HAZARD_ART.map(&:last).uniq
  def self.hazard_test_name(art) = art.delete_prefix('hazard_').tr('_', ' ').capitalize

  # The test: every hazard along the bottom of the story, as large as they all
  # fit. @return [Array] each one's picture name, x, y and size
  def self.hazard_test_places(look, w, h)
    arts = hazard_test_arts
    wide = w - (2 * HAZARD_CORNER_EDGE)
    size, cols = (1..arts.size).map { |n| [[wide / n, (h - 8) / (arts.size.to_f / n).ceil, look[:size]].min.floor, n] }.max
    return [] if size < 24

    rows = (arts.size.to_f / cols).ceil
    cell = [wide / cols, size + 24].min
    left = w - HAZARD_CORNER_EDGE - (cell * cols)
    arts.each_with_index.map { |art, i| [art, left + (cell * (i % cols)) + ((cell - size) / 2), h - 4 - (size * (rows - (i / cols))), size] }
  end

  # Words on a dark plate, drawn over the story's.
  # right: where the plate ends; else it is centered on x, in width.
  def self.hazard_plate(l, text, x, y, width, right: false)
    text = clip_w(text, width - 8, BODY_SIZE)
    pw = [(text_w(text, BODY_SIZE, strong: true) + 10).ceil, width].min
    px = right ? x + width - pw : x + ((width - pw) / 2)
    l << { kind: :rectangle, mode: :fill, x: px, y: y, w: pw, h: row_px, color: rgb(0, 0, 0, 0.85) }
    label(l, px, y, pw, row_px, text, VALUE, size: BODY_SIZE, align: :center, strong: true)
  end

  # A hazard's name in width pixels, x2 for two of it: a long one loses its
  # first words, never the last, which says what it is.
  def self.hazard_plate_name(name, count, width)
    words = name.split
    tail = count > 1 ? " x#{count}" : ''
    words.shift while words.size > 1 && text_w(words.join(' ') + tail, BODY_SIZE, strong: true) > width - 10
    words.join(' ') + tail
  end

  # For a story w by h pixels: the pictures behind its words, and the plates
  # over them. The first hazard is in the corner, the others to its left; more
  # of one name are one picture with x2. No larger than fits the lower part.
  # The names are at the pictures' top, off the story's newest lines.
  # listed: a module on the page shows them.
  # @return [Array<Array<Hash>>] two lists of layers, empty with nothing to show
  def self.hazard_corner_layers(m, src, w, h, listed)
    look = m[:hazard_corner]
    return [[], []] unless look && src[:pics] && !text_mode? && look[:mode] != 'off' && (!listed || look[:mode] == 'both')

    picture = ->(arts, x, y, size) { { kind: :image, x: x, y: y, w: size, h: size, opacity: look[:strength] / 100.0, **hazard_corner_image(src, arts) } }
    plates = []
    if look[:test]
      pics = hazard_test_places(look, w, h).map do |art, x, y, size|
        hazard_plate(plates, hazard_test_name(art), x, y + ((size - row_px) * 2 / 3), size)
        picture.([art], x, y, size)
      end
      return [pics, plates]
    end

    names = ((m[:suite] || {})[:creatures] || {})[:hazards].to_a.map { |name| name.to_s.downcase }.tally.to_a
    return [[], []] if names.empty?

    shown = names.first(HAZARD_CORNER_MOST)
    size = [look[:size], ((w - (2 * HAZARD_CORNER_EDGE)) / shown.size.to_f).floor, (h * 0.75).floor].min
    return [[], []] if size < 24

    y = h - size - 4
    pics = shown.each_with_index.map do |(name, count), i|
      x = w - HAZARD_CORNER_EDGE - (size * (i + 1))
      if look[:names]
        hazard_plate(plates, hazard_plate_name(name, count, size), x, y, size)
      elsif count > 1
        hazard_plate(plates, "x#{count}", x, h - 4 - row_px, size, right: true)
      end
      picture.(hazard_arts(name), x, y, size)
    end
    more = names.drop(shown.size).sum(&:last)
    hazard_plate(plates, "+#{more}", pics.last[:x], y + (look[:names] ? row_px : 0), size) if more.positive?
    [pics, plates]
  end
end
