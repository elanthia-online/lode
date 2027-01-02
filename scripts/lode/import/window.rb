# Import and export: the window's own size and place on the screen.

module Lode
  WINDOW_TRIES = 6 # moves before what the window has is taken
  WINDOW_SETTLE = 0.6 # seconds for the page to report where a move left it
  WINDOW_NEAR = 2 # pixels off that still count as there
  WINDOW_SIZES = (100..16_384)
  WINDOW_LOCK_WAIT = 5 # seconds before a window that did not take its locked size is tried again
  WINDOW_PLACES = (-65_536..65_536)

  # Moves this script's window. Windows only: a page may not move itself to
  # another screen, and WebUI has no call for it.
  module WindowMover
    CLASS = 'Chrome_WidgetWin_1'.freeze
    PER_MONITOR = -4 # DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2: real pixels on every screen
    NOZORDER_NOACTIVATE = 0x14
    SHOWNOACTIVATE = 4
    TITLE_BAR = 32
    NEAREST = 2

    class << self
      def api
        return @api if defined?(@api)

        @api = Gem.win_platform? ? load_api : nil
      rescue StandardError, LoadError
        @api = nil
      end

      def ready? = !api.nil?

      # Moves and sizes the window by what the page says it is off, in the
      # page's pixels.
      # @return [Symbol, nil] :moved, :away when no screen shows that place, nil
      #   when there is no single window of that title or Windows refused
      def nudge(title, left, top, width, height)
        return unless ready?

        before = api.SetThreadDpiAwarenessContext(PER_MONITOR)
        hwnd = window(title) or return
        if !api.IsZoomed(hwnd).zero? || !api.IsIconic(hwnd).zero?
          api.ShowWindow(hwnd, SHOWNOACTIVATE) # measured again before it is moved
          return :moved
        end
        rect = [0, 0, 0, 0].pack('l4')
        return if api.GetWindowRect(hwnd, rect).zero?

        x, y, right, bottom = rect.unpack('l4')
        by = [api.GetDpiForWindow(hwnd), 96].max / 96.0
        w = right - x + (width * by).round
        h = bottom - y + (height * by).round
        x += (left * by).round
        y += (top * by).round
        unless on_screen?(x, y, w)
          # Off by this screen's scale, maybe: the nearest one's is the one to
          # measure with, so go there first. From there, it is off for real.
          near = api.MonitorFromRect([x, y, x + w, y + TITLE_BAR].pack('l4'), NEAREST)
          return :away if near == api.MonitorFromWindow(hwnd, NEAREST)

          info = [40, *([0] * 9)].pack('L l8 L')
          return if api.GetMonitorInfoW(near, info).zero?

          x, y = info.unpack('L l8 L')[5, 2]
        end

        api.SetWindowPos(hwnd, nil, x, y, w, h, NOZORDER_NOACTIVATE).zero? ? nil : :moved
      ensure
        api.SetThreadDpiAwarenessContext(before) if before
      end

      # Puts the window's title bar at the top of the screen it is on (under a taskbar kept there), its side and size as they are.
      # @return [Symbol, nil] :moved, nil when there is no single window of that title or Windows refused
      def top(title)
        return unless ready?

        before = api.SetThreadDpiAwarenessContext(PER_MONITOR)
        hwnd = window(title) or return
        return :moved unless api.IsZoomed(hwnd).zero? && api.IsIconic(hwnd).zero?

        rect = [0, 0, 0, 0].pack('l4')
        info = [40, *([0] * 9)].pack('L l8 L')
        return if api.GetWindowRect(hwnd, rect).zero? || api.GetMonitorInfoW(api.MonitorFromWindow(hwnd, NEAREST), info).zero?

        x, y, right, bottom = rect.unpack('l4')
        up = info.unpack('L l8 L')[6]
        return :moved if y == up

        api.SetWindowPos(hwnd, nil, x, up, right - x, bottom - y, NOZORDER_NOACTIVATE).zero? ? nil : :moved
      ensure
        api.SetThreadDpiAwarenessContext(before) if before
      end

      private

      def on_screen?(x, y, width) = !api.MonitorFromRect([x, y, x + width, y + TITLE_BAR].pack('l4'), 0).null?

      # Two windows of one title (the same name in two games) are told apart by
      # nothing here, so neither is moved.
      def window(title)
        wide = ->(s) { "#{s}\0".encode('UTF-16LE') }
        first = api.FindWindowExW(nil, nil, wide.(CLASS), wide.(title))
        return if first.null?

        api.FindWindowExW(nil, first, wide.(CLASS), wide.(title)).null? ? first : nil
      end

      def load_api
        require 'fiddle/import'
        Module.new do
          extend Fiddle::Importer
          dlload 'user32'
          extern 'void* FindWindowExW(void*, void*, void*, void*)'
          extern 'intptr_t SetThreadDpiAwarenessContext(intptr_t)'
          extern 'unsigned int GetDpiForWindow(void*)'
          extern 'int GetWindowRect(void*, void*)'
          extern 'void* MonitorFromRect(void*, unsigned int)'
          extern 'void* MonitorFromWindow(void*, unsigned int)'
          extern 'int GetMonitorInfoW(void*, void*)'
          extern 'int IsZoomed(void*)'
          extern 'int IsIconic(void*)'
          extern 'int ShowWindow(void*, int)'
          extern 'int SetWindowPos(void*, void*, int, int, int, int, unsigned int)'
        end
      end
    end
  end

  def self.window_title = "#{Char.name} - LODE"

  # The window's size and place now, as the page last reported them.
  # @return [Hash, nil] as settings['window'] keeps them
  def self.window_now
    g = @suite_page&.window_geometry
    g && { 'width' => g[:width].to_i, 'height' => g[:height].to_i, 'position' => g[:position].to_a.map(&:to_i) }
  end

  # The size the window is locked to (SETTINGS, Window frame).
  # @return [Array<Integer>, nil] width and height, nil while it is not locked or has no size yet
  def self.window_lock
    return nil unless settings['window-lock']

    size = %w[window-width window-height].map { |k| settings[k].to_i }
    size.all? { |n| WINDOW_SIZES.cover?(n) } ? size : nil
  end

  # The size the arrangement has with nothing shrunk or grown to fit a window.
  # @return [Array<Integer>] width and height, [0, 0] before there is a page
  def self.window_own_size
    model ? page_size(model) : [0, 0]
  rescue StandardError
    [0, 0]
  end

  # Locks the window to that size.
  # @return [Array<String>] the settings it changed
  def self.window_lock_own
    size = window_own_size
    return [] unless size.all? { |n| WINDOW_SIZES.cover?(n) }

    @window_lock_at = nil
    now = { 'window-lock' => true, 'window-width' => size[0], 'window-height' => size[1] }
    now.reject { |k, v| settings[k] == v }.each { |k, v| settings[k] = v }.keys
  end

  # What SETTINGS shows for a side of the lock: the one given, else the window's now.
  def self.window_lock_value(key)
    given = settings[key].to_i
    return given if WINDOW_SIZES.cover?(given)

    (window_now || settings['window'] || {})[key.delete_prefix('window-')].to_i
  end

  # Once for each window opened, with SETTINGS' "title bar at the top of the screen" on.
  def self.window_top_tick
    return if !settings['window-top'] || @window_goal || @window_topped.equal?(@suite_page) || window_now.nil?

    @window_topped = @suite_page
    WindowMover.top(window_title)
  end

  # From the main loop: a locked window of another size goes back to its own. Locked with
  # no size given, the size it has now is the one.
  def self.window_lock_tick(now = Time.now)
    window_top_tick
    return if !settings['window-lock'] || @window_goal || (@window_lock_at && now < @window_lock_at)

    is = window_now or return
    %w[width height].each { |k| settings["window-#{k}"] = is[k] unless WINDOW_SIZES.cover?(settings["window-#{k}"].to_i) }
    lock = window_lock
    return if lock.nil? || !WindowMover.ready? || [lock[0] - is['width'], lock[1] - is['height']].all?(&:zero?) # (to the pixel: one short and the page scrolls)

    @window_lock_at = now + WINDOW_LOCK_WAIT
    @window_goal = { want: { 'width' => lock[0], 'height' => lock[1] }, tries: 0, at: now + WINDOW_SETTLE, lock: true }
  end

  # A window from a file, or :bad. Its place may be missing, not half there.
  def self.window_clean(v)
    return :bad unless v.is_a?(Hash) && %w[width height].all? { |k| v[k].is_a?(Integer) && WINDOW_SIZES.cover?(v[k]) }

    at = v['position']
    ok = at.is_a?(Array) && at.size == 2 && at.all? { |n| n.is_a?(Integer) && WINDOW_PLACES.cover?(n) }
    v.slice('width', 'height').merge(ok ? { 'position' => at } : {})
  end

  # Takes the window to an imported size and place: now where it can be moved,
  # else when LODE next starts.
  # @return [Symbol] :now or :later
  def self.window_go(want)
    @scale_changed = false # the file's size wins over a new Size not yet used
    return window_later(want) unless WindowMover.ready? && window_now

    @window_kept = nil
    @window_goal = { want: want, tries: 0, at: Time.now }
    :now
  end

  # Kept as it is, whatever the window does, until LODE starts again.
  def self.window_later(want)
    @window_goal = nil
    @window_kept = want
    settings['window'] = want
    save_settings
    :later
  end

  # From the main loop: moves by how far off the page says the window is, and
  # looks again. Screens of different scales take more than one move.
  def self.window_goal_tick(now = Time.now)
    goal = @window_goal
    return if goal.nil? || now < goal[:at]

    is = window_now
    want = goal[:want]
    off = ->(k, i = nil) { i ? want[k][i] - is[k][i] : want[k] - is[k] }
    move = (want['position'] ? [off.('position', 0), off.('position', 1)] : [0, 0]) + [off.('width'), off.('height')]
    near = goal[:lock] ? 0 : WINDOW_NEAR
    return @window_goal = nil if move.all? { |n| n.abs <= near } || goal[:tries] >= WINDOW_TRIES

    goal[:tries] += 1
    goal[:at] = now + WINDOW_SETTLE
    case WindowMover.nudge(window_title, *move)
    when :away
      goal[:want] = want.reject { |k, _| k == 'position' }
      goal[:at] = now
      msg 'The file\'s window was on a screen this computer does not have, so it is on the nearest one.'
    when nil
      return @window_goal = nil if goal[:lock] # tried again in a while

      window_later(want)
      msg 'The window could not be moved from here: it takes the file\'s size and place when LODE starts again.'
    end
  end
end
