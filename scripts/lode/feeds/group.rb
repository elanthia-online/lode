# Your group, or everyone in the room, in BATTLE: who is in it, how they are, and their health.
require 'fileutils'
require 'json'

module Lode
  # The game never says how much health another player has. Your own characters
  # tell each other instead: each LODE leaves its character's health in a small
  # file on this computer, which the others read. Nothing goes out of it.
  GROUP_TELL = 1 # seconds between two changes told
  GROUP_STILL = 20 # told again after this long with no change, so it is known to be fresh
  GROUP_STALE = 60 # not shown when it is older
  GROUP_ASK = 60 # seconds between two quiet GROUPs, while Lich does not know the group
  # Its answer; the first one after you leave a group has the game's indicator before it.
  GROUP_ANSWER = /^(?:<indicator [^>]*>)*You are (?:not currently in a group|leading|grouped with)\b/.freeze

  def self.group_folder = File.join(DATA_DIR, XMLData.game.to_s, 'lode_group')
  def self.group_file(name) = name.to_s.match?(/\A[A-Za-z]+\z/) ? File.join(group_folder, "#{name}.json") : nil

  def self.group_tick
    group_tell
    group_ask
  end

  # Only with someone else in the room: hunting alone writes nothing.
  def self.group_tell
    return if (GameObj.pcs || []).empty?

    hp = [Char.health.to_i, Char.max_health.to_i]
    now = Time.now
    path = group_file(Char.name)
    return unless path && hp[1].positive?
    return if @group_told && now - @group_told[1] < (hp == @group_told[0] ? GROUP_STILL : GROUP_TELL)

    @group_told = [hp, now]
    FileUtils.mkdir_p(group_folder)
    File.write(path, JSON.generate('hp' => hp, 'at' => now.to_i))
  end

  def self.group_stop
    path = @group_told && group_file(Char.name)
    @group_told = nil
    File.delete(path) if path && File.exist?(path)
  end

  # Lich forgets who is in the group when you join another one, until GROUP is
  # sent: asked quietly, only while BATTLE shows the group.
  def self.group_ask
    return unless (settings['battle-group'] == true || settings['battle-room'] == true) && part_shown?(model && model[:l6], 'battle')
    return unless Group.respond_to?(:checked?) && !Group.checked?
    return if (@group_asked && Time.now - @group_asked < GROUP_ASK) || Script.running?('go2') || LodeCharManager.open?

    asked = quiet_job { Lich::Util.quiet_command_xml('group', GROUP_ANSWER, /<prompt/) }
    @group_asked = Time.now if asked
  end

  # A character's health as its own LODE told it: [now, most], or nil.
  def self.group_health(name)
    path = group_file(name)
    return unless path

    seen = ((@group_heard ||= {})[name] ||= { read: nil, hp: nil, at: 0 })
    if seen[:read].nil? || (Time.now - seen[:read]).abs >= 0.5
      seen[:read] = Time.now
      begin
        said = JSON.parse(File.read(path))
        hp = said['hp']
        seen.merge!(hp: [hp[0].clamp(0, hp[1]), hp[1]], at: said['at'].to_i) if hp.is_a?(Array) && hp.size == 2 && hp.all?(Integer) && hp[1].positive?
      rescue SystemCallError
        seen[:hp] = nil # no file: that character is not in LODE here
      rescue StandardError
        nil # caught while it was being written: what it said before
      end
    end
    seen[:hp] if seen[:hp] && Time.now.to_i - seen[:at] <= GROUP_STALE
  end

  # Your group without you, for BATTLE. players: players_state, which PLAYERS shows too.
  def self.battle_group(players)
    here = ((players || {})[:list] || []).to_h { |pc| [pc[:name], pc] }
    (group_nouns.uniq - [Char.name.to_s, '']).map do |name| # (Lich has no name for one it has not seen yet)
      pc = here[name] || {}
      { name: name, status: pc[:status], badge: (pc[:badges] || []).first, lich: (pc[:badge_lich] || []).first, hp: group_health(name), away: pc.empty?, group: true }
    end
  end

  # The players along BATTLE's top: your group, everyone in the room (your
  # group first, as in PLAYERS), or both, which has the group's absent ones too.
  def self.battle_people(players, group:, room:)
    list = group ? battle_group(players) : []
    return list unless room

    have = list.map { |pc| pc[:name] }
    list + ((players || {})[:list] || []).reject { |pc| have.include?(pc[:name]) }.map do |pc|
      { name: pc[:name], status: pc[:status], badge: (pc[:badges] || []).first, lich: (pc[:badge_lich] || []).first, hp: group_health(pc[:name]), away: false,
        group: pc[:group] ? true : false }
    end
  end

  # For BATTLE's test, when you have none.
  def self.battle_test_group
    [['First', nil, [212, 250]], ['Second', 'stunned', [96, 180]], ['Third', 'prone', [31, 205]], ['Fourth', 'dead', nil]].map do |name, status, hp|
      { name: name, status: status, badge: status && status_icon(status), lich: status && LichArt.player(status), hp: hp, away: false }
    end
  end
end
