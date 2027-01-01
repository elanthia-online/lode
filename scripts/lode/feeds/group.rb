# Your group, or everyone in the room, in BATTLE: who is in it, how they are, their health and their injuries.
require 'fileutils'
require 'json'

module Lode
  # The game never says how much health another player has, nor where they are
  # hurt. Your own characters tell each other instead: each LODE leaves its
  # character's health, injuries and statuses in a small file on this computer,
  # which the others read. Nothing goes out of it.
  GROUP_TELL = 1 # seconds between two changes told
  GROUP_STILL = 20 # told again after this long with no change, so it is known to be fresh
  GROUP_STALE = 60 # not shown when it is older
  GROUP_ASK = 60 # seconds between two quiet GROUPs, while Lich does not know the group
  GROUP_STATUS_MOST = 12 # statuses told, and read
  # The room's word for a condition, where the name its own LODE tells is no form of that word.
  GROUP_SAME_WORDS = { 'held' => 'bind', 'bound' => 'bind', 'unconscious' => 'sleep', 'lying down' => 'prone' }.freeze
  GROUP_STATUS_NAME = /\A[A-Za-z][A-Za-z0-9' ()-]{0,39}\z/.freeze # an effect's name, and nothing else
  GROUP_TOLD = %i[dead posture hidden debuff].freeze # the effects that are told: how you are, not your spells
  # A posture's picture by the name your effects give it (the debuffs have DEBUFF_GLYPHS).
  GROUP_POSTURES = { 'Dead' => 'skull.dead', 'Kneeling' => 'kneel.posture', 'Prone' => 'down.posture', 'Sitting' => 'chair.posture', 'Hidden' => 'unseen.hidden' }.freeze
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

    hurt, said = group_mine
    told = [hp, hurt, said]
    return if @group_told && now - @group_told[1] < (told == @group_told[0] ? GROUP_STILL : GROUP_TELL)

    @group_told = [told, now]
    FileUtils.mkdir_p(group_folder)
    # (an earlier LODE reads 'hp' and 'at' and leaves the rest)
    File.write(path, JSON.generate('hp' => hp, 'at' => now.to_i, 'hurt' => hurt, 'st' => said))
  end

  # What this character tells besides its health, as its own page shows them:
  # where it is hurt ({ area => [wound, scar] }, the hurt areas only), and its
  # statuses and debuffs by name.
  def self.group_mine
    m = model || {}
    hurt = (m[:wounds] || {}).select { |area, ranks| BODY.key?(area) && Array(ranks).any? { |n| n.to_i.positive? } }
    hurt = hurt.transform_values { |ranks| [ranks[0].to_i.clamp(0, 3), ranks[1].to_i.clamp(0, 3)] }
    said = (m.dig(:suite, :effects) || []).select { |fx| GROUP_TOLD.include?(fx[:color]) }.map { |fx| fx[:name].to_s }.grep(GROUP_STATUS_NAME).uniq.first(GROUP_STATUS_MOST)
    [hurt, said]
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

  # What a character's own LODE told: { hp: [now, most], hurt:, st: }, or nil
  # when it told nothing, or too long ago. hurt and st are nil from a LODE that
  # does not tell them. Nothing in the file is trusted: each part is what it
  # has to be, or it is left out.
  def self.group_read(name)
    path = group_file(name)
    return unless path

    seen = ((@group_heard ||= {})[name] ||= { read: nil, hp: nil, at: 0 })
    if seen[:read].nil? || (Time.now - seen[:read]).abs >= 0.5
      seen[:read] = Time.now
      begin
        said = JSON.parse(File.read(path))
        hp = said['hp']
        if hp.is_a?(Array) && hp.size == 2 && hp.all?(Integer) && hp[1].positive?
          seen.merge!(hp: [hp[0].clamp(0, hp[1]), hp[1]], at: said['at'].to_i, hurt: group_hurt_read(said['hurt']), st: group_statuses_read(said['st']))
        end
      rescue SystemCallError
        seen.merge!(hp: nil, hurt: nil, st: nil) # no file: that character is not in LODE here
      rescue StandardError
        nil # caught while it was being written: what it said before
      end
    end
    seen if seen[:hp] && Time.now.to_i - seen[:at] <= GROUP_STALE
  end

  # A character's health as its own LODE told it: [now, most], or nil.
  def self.group_health(name) = (group_read(name) || {})[:hp]

  # The injuries a file tells: the areas there are, each with a wound and a scar from 0 to 3, the hurt ones only.
  def self.group_hurt_read(said)
    return nil unless said.is_a?(Hash)

    said.slice(*BODY.keys).select { |_, ranks| ranks.is_a?(Array) && ranks.size == 2 && ranks.all?(Integer) && ranks.any?(&:positive?) }
        .transform_values { |ranks| ranks.map { |n| n.clamp(0, 3) } }
  end

  # The statuses a file tells: names as effects have them, and no more than a character tells.
  def self.group_statuses_read(said)
    return nil unless said.is_a?(Array)

    said.select { |name| name.is_a?(String) && name.match?(GROUP_STATUS_NAME) }.uniq.first(GROUP_STATUS_MOST)
  end

  # One of your group's statuses as pictures: what the room shows of them, then
  # what their own LODE tells (bleeding, poisoned and the like, which nobody
  # else sees). One condition is there once, the room's "stunned" and the told
  # "Stunned"; two that only share a picture (dazed and vertigo, or the many
  # with no picture of their own) are both there, and the tip names each.
  # @return [Array<Hash>] icon, lich and name each
  def self.group_marks(pc, told)
    marks = []
    spec = (pc[:badges] || []).first
    marks << { icon: spec, lich: (pc[:badge_lich] || []).first, name: pc[:status].to_s } if spec
    (told || []).each do |name|
      thorns = name.match?(WALL_OF_THORNS)
      marks << { icon: GROUP_POSTURES[name] || "#{DEBUFF_GLYPHS[name] || (thorns ? 'vial' : 'bang')}.debuff", lich: LichArt.effect(name) || (thorns ? 'poisoned' : nil), name: name }
    end
    marks.each_with_object([]) { |mk, kept| kept << mk unless kept.any? { |one| group_same?(one, mk) } }.first(GROUP_STATUS_MOST + 1) # (the room's, and as many as are told)
  end

  # Whether two of them are one condition: the same picture, and the same name, one word in
  # two forms (stunned and Stunned, calmed and Calm, hidden and Hiding, Confused and Confusion),
  # or the room's own word for it (held and Bind, unconscious and Sleep).
  def self.group_same?(one, other)
    return false unless one[:icon].split('.').first == other[:icon].split('.').first

    names = [one, other].map { |mk| mk[:name].to_s.downcase }.map { |name| GROUP_SAME_WORDS[name] || name }
    return true if names.uniq.size == 1
    return false if names.any? { |name| name.match?(/[^a-z]/) } # (Crippled - Legs is not Crippled - Right Limb)

    short, long = names.map { |name| name.sub(/(?:ing|ion|ed|en|s)\z/, '') }.sort_by(&:size)
    short.size >= 3 && long.start_with?(short)
  end

  # One of the players along BATTLE's top. member: in your group; hurt: with
  # their injuries and all their statuses, which your group alone has.
  def self.battle_person(name, pc, member, hurt)
    told = group_read(name) || {}
    one = { name: name, status: pc[:status], badge: (pc[:badges] || []).first, lich: (pc[:badge_lich] || []).first, hp: told[:hp], away: pc.empty?, group: member }
    member && hurt ? one.merge(hurt: told[:hurt], marks: group_marks(pc, told[:st])) : one
  end

  # Your group without you, for BATTLE. players: players_state, which PLAYERS shows too.
  def self.battle_group(players, hurt: false)
    here = ((players || {})[:list] || []).to_h { |pc| [pc[:name], pc] }
    # (Lich has no name for one it has not seen yet)
    (group_nouns.uniq - [Char.name.to_s, '']).map { |name| battle_person(name, here[name] || {}, true, hurt) }
  end

  # The players along BATTLE's top: your group, everyone in the room (your
  # group first, as in PLAYERS), or both, which has the group's absent ones too.
  def self.battle_people(players, group:, room:, hurt: false, **)
    list = group ? battle_group(players, hurt: hurt) : []
    return list unless room

    have = list.map { |pc| pc[:name] }
    list + ((players || {})[:list] || []).reject { |pc| have.include?(pc[:name]) }.map { |pc| battle_person(pc[:name], pc, pc[:group] ? true : false, hurt) }
  end

  # For BATTLE's test, when you have none.
  def self.battle_test_group
    hurts = settings['battle-group-hurt'] != false
    [['First', nil, [212, 250], {}], ['Second', 'stunned', [96, 180], { 'rightArm' => [2, 0], 'nsys' => [1, 0] }], ['Third', 'prone', [31, 205], { 'leftLeg' => [3, 0], 'chest' => [0, 2] }],
     ['Fourth', 'dead', nil, nil]].map do |name, status, hp, hurt|
      one = { name: name, status: status, badge: status && status_icon(status), lich: status && LichArt.player(status), hp: hp, away: false }
      pc = status ? { status: status, badges: [one[:badge]].compact, badge_lich: [one[:lich]] } : {}
      hurts ? one.merge(hurt: hurt, marks: group_marks(pc, name == 'Second' ? ['Bleeding'] : [])) : one
    end
  end
end
