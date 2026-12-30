# The command line.

module Lode
  # --- the command line ----------------------------------------------------------
  def self.prompt_text = (@prompt_text ||= +'')
  def self.prompt_rev = (@prompt_rev ||= 1)
  def self.prompt_history = (@prompt_history ||= [])

  def self.prompt_typed(text)
    @prompt_caret = nil # where the caret goes is the page's again
    @prompt_text = text.to_s.dup
  end

  # rev names the text box (a new one starts empty); focus moves the focus to it.
  def self.prompt_focus = (@prompt_focus ||= 1)

  def self.prompt_state
    st = { text: prompt_text, rev: prompt_rev, focus: prompt_focus, caret: @prompt_caret, ask: macro_ask_hint, script: script_running? }
    st.merge!(set: macro_set_name, macros: macros_on?, set_menu: macro_menu_state) if macro_keys?
    st
  end

  # After a click elsewhere in the window, typing goes to the command line again.
  def self.prompt_refocus = (@prompt_focus = prompt_focus + 1)

  # Enter: the command goes out as if typed in the front end (;commands and
  # the command hooks included), and the line starts empty.
  def self.prompt_submit(text = prompt_text)
    return macro_answer(text) if @macro_ask

    text = text.to_s.dup
    @prompt_text = +''
    @prompt_caret = nil
    @prompt_rev = prompt_rev + 1
    prompt_refocus
    @prompt_at = nil
    unless text.strip.empty?
      prompt_history.delete(text)
      prompt_history << text
      prompt_history.shift while prompt_history.size > STORY_HISTORY
    end
    # QUIT or EXIT with no front end: log out as the window's close does.
    if sole_frontend? && Lich::Common::ShutdownIntent.user_exit_command?(text)
      @end_session = @quit_typed = true
      return
    end
    (line = script_command(text)) && do_client(line.dup)
  rescue StandardError => e
    msg "Could not send that: #{e.message}"
  end

  # Up or Ctrl+Up (older, step -1) and Down or Ctrl+Down (newer, +1) through the commands sent.
  def self.prompt_recall(step)
    h = prompt_history
    return if h.empty?

    @prompt_at = ((@prompt_at || h.size) + step).clamp(0, h.size)
    @prompt_text = @prompt_at == h.size ? +'' : h[@prompt_at].dup
    @prompt_caret = nil
    @prompt_rev = prompt_rev + 1
    prompt_refocus
  end
end
