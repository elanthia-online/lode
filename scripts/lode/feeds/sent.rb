# Which commands that went to the game still wait for their prompt.

module Lode
  SENT_ANSWER_SECS = 5 # a command is owed its answer this long
  SENT_OWED_MOST = 20

  # The commands sent since it was made, typed or a script's, that the game has
  # not answered yet. Each has SENT_ANSWER_SECS of its own, so one that gets no
  # prompt is owed none after them, whatever is sent meanwhile. Commands for
  # Lich or LODE are not waited for. Told of each prompt by whoever listens;
  # asked from any thread.
  class SentCommands
    # One that goes to Lich (;go2) or LODE (*lode), not to the game.
    def self.here?(line) = line.to_s.match?(/\A(?:<c>)?(?:#{Regexp.escape($clean_lich_char || ';')}|\*)/)

    def initialize
      @lock = Mutex.new
      @last = $_CLIENTBUFFER_&.last || :none # (only what is sent from now on is waited for)
      @owed = []
      @sent_at = Time.now.to_f # (what was sent just before may be on its way still)
    end

    def waiting?
      @lock.synchronize do
        look
        owed_now.any?
      end
    end

    # Nothing waits, and nothing was sent for so long. For who sends a command of
    # LODE's own and takes the answer that comes next: the game sends prompts that
    # answer nothing too, and one of those can come before the answer.
    def clear?(secs)
      @lock.synchronize do
        look
        owed_now.empty? && (Time.now.to_f - @sent_at.to_f).abs >= secs # (whichever way the clock went)
      end
    end

    # A prompt does not say what it answers: it is the oldest command's. When something has been
    # owed without a break for twice SENT_ANSWER_SECS, one of them had no prompt: then it is the
    # newest's, and the one without runs out.
    def prompted
      @lock.synchronize do
        look
        owed = owed_now
        stuck = Time.now.to_f - @owed_from.to_f > 2 * SENT_ANSWER_SECS
        @owed = stuck ? owed[0...-1] : owed.drop(1)
      end
    end

    private

    # When each command that still waits was sent, the oldest first.
    def owed_now
      late = Time.now.to_f - SENT_ANSWER_SECS
      @owed = @owed.select { |at| at > late }
    end

    # Takes in the commands sent since the last look.
    def look
      sent = $_CLIENTBUFFER_
      last = sent&.last
      return if last.nil? || last.equal?(@last)

      at = @last == :none ? -1 : sent.rindex { |one| one.equal?(@last) } # (:none: nothing had been sent when this was made)
      more = (at ? sent.to_a.drop(at + 1) : [last]).count { |one| !self.class.here?(one) }
      @last = last
      return unless more.positive?

      @sent_at = now = Time.now.to_f
      owed = owed_now
      @owed_from = now if owed.empty?
      @owed = (owed + ([now] * [more, SENT_OWED_MOST].min)).last(SENT_OWED_MOST)
    rescue StandardError
      nil
    end
  end
end
