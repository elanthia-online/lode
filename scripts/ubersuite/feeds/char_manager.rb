# The character manager's CHECK IN menu.

# --- the character manager ----------------------------------------------------
# CHECK IN at an inn (and a login that lands there) opens the game's
# character manager, which takes every line typed as a menu choice: a quiet
# check sent then is "not a valid option" at best, and a late digit picks a
# skill. It opens with its title and closes when you check back out
# ("Leaving your room, you check back out of ...") or a room shows again
# (its exits line). While it is open nothing of the suite's own goes out.
module UberSuiteCharManager
  HOOK = 'ubersuite_webui_char_manager'.freeze
  # The title is a line of its own: a player who says it does not open anything.
  OPEN_RE = /^\s*GEMSTONE IV CHARACTER MANAGER SYSTEM\s*$/.freeze
  CLOSE_RE = /^\s*(?:Leaving your room, you check back out of|Obvious (?:exits|paths):)/.freeze
  @open = false

  class << self
    def open? = @open ? true : false

    def observe(server_string)
      s = server_string.to_s
      # A plain text test first: this sees every line the game sends.
      if @open
        return unless s.include?('Leaving your room') || s.include?('Obvious ')

        @open = false if s.gsub(/<[^>]*>/, '').match?(CLOSE_RE)
      elsif s.include?('CHARACTER MANAGER SYSTEM')
        @open = true if s.gsub(/<[^>]*>/, '').match?(OPEN_RE)
      end
    end

    # Started inside the menu (a login that lands there): the last lines say so.
    def start(recent = (reget(60) rescue nil))
      plain = Array(recent).map { |l| l.to_s.gsub(/<[^>]*>/, '') }
      last = plain.reverse_each.find { |l| l.match?(OPEN_RE) || l.match?(CLOSE_RE) }
      @open = last.to_s.match?(OPEN_RE)
      DownstreamHook.remove(HOOK) rescue nil
      DownstreamHook.add(HOOK, proc do |server_string|
        begin
          observe(server_string)
        rescue StandardError
          nil
        end
        server_string
      end, persist: false)
    end

    def stop
      DownstreamHook.remove(HOOK) rescue nil
      @open = false
    end
  end
end
