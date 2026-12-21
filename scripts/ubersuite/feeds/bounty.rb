# The bounty task: what it says and who takes it.

def UberSuiteCreatures.parse_bounty_from_checkbounty
  bounty_text = checkbounty

  # Clear everything first
  @cw_bounty_task_type = nil
  @cw_bounty_total = nil
  @cw_bounty_remaining = nil
  @cw_bounty_location = nil
  @cw_bounty_gem = nil
  @cw_bounty_skin = nil
  @cw_bounty_heirloom = nil
  @cw_bounty_target_creature = nil
  @cw_bounty_herb = nil
  @cw_bounty_kills_total = nil
  @cw_bounty_kills_remaining = nil
  @cw_bounty_turnin_npc = nil

  if bounty_text =~ /You are not currently assigned a task/i
    @cw_bounty_task_type = :none

  elsif bounty_text =~ /You have located (?:an? |a pair of |some )(.+?) and should bring/i
    @cw_bounty_task_type = :completeheirloom
    @cw_bounty_heirloom = bounty_text.match(/You have located (?:an? |a pair of |some )(.+?) and should bring/i)[1]

  elsif bounty_text =~ /report back to/i
    @cw_bounty_task_type = :completeguard
    @cw_bounty_turnin_npc = bounty_text.match(/report back to (.+?)\./i)&.[](1)

  elsif bounty_text =~ /made contact with the child you are to rescue/i &&
        bounty_text =~ /must get (?:him|her) back alive/i
    @cw_bounty_task_type = :completerescue
    @cw_bounty_turnin_npc = if bounty_text =~ /Icemule Trace gate guards?.*?(?:half(?:l|)ing )?Belle/i
                              "Icemule gate guard or Belle (Pinefar)"
                            else
                              "gate guard or Belle"
                            end

  elsif bounty_text =~ /child you were tasked to rescue is gone/i &&
        bounty_text =~ /task is failed/i
    @cw_bounty_task_type = :rescuefailed

  elsif bounty_text =~ /Guild to receive your reward/i
    @cw_bounty_task_type = :completeguild
  elsif bounty_text =~ /(visit|head|go|return)\s+(?:to\s+)?the Adventurer'?s Guild/i ||
        bounty_text =~ /talk to (?:the )?Guild Taskmaster/i
    @cw_bounty_task_type = :guildvisit

  elsif bounty_text =~ /task here from the town of (.+?)\.  It appears they have a bandit problem/i
    @cw_bounty_task_type = :bandit
    @cw_bounty_remaining = "Ask Guard for Details"
    @cw_bounty_location = bounty_text.match(/task here from the town of (.+?)\.  It appears they have a bandit problem/i)[1]

  elsif bounty_text =~ /You have been tasked to suppress bandit activity (?:on|in the|in) (.+?) (?:near|between)/i && bounty_text =~ /You need to kill (\d+)/i
    @cw_bounty_task_type = :banditspecifics
    @cw_bounty_location = bounty_text.match(/You have been tasked to suppress bandit activity (?:on|in the|in) (.+?) (?:near|between)/i)[1]
    @cw_bounty_remaining = bounty_text.match(/You need to kill (\d+)/i)[1].to_i
  # ###################escort
  elsif bounty_text =~ /protective escort/i && bounty_text =~ /safety to (.+?) as/i && bounty_text =~ /(?:inside the |area just |south end )(.+?) and wait/i
    @cw_bounty_task_type = :escort
    @cw_bounty_escort = bounty_text.match(/(?:inside the |area just |south end )(.+?) and wait/i)[1]
    @cw_bounty_location = bounty_text.match(/safety to (.+?) as/i)[1]

  elsif bounty_text =~ /(?:town|outpost) of ([^\.]+)\.\s+The local gem dealer/i
    @cw_bounty_task_type = :gem
    @cw_bounty_remaining = "Ask Gem Dealer for Details"
    @cw_bounty_location = bounty_text.match(/(?:town|outpost) of ([^\.]+)\.\s+The local gem dealer/i)[1]
  # ###################GEM
  elsif bounty_text =~ /The gem dealer in (.+?),/i && bounty_text =~ /The gem dealer in .*? requesting (.+?)\./i && bounty_text =~ /You have been tasked to retrieve (\d+) (?:more )?of them/i
    @cw_bounty_task_type = :gemspecifics
    @cw_bounty_gem = bounty_text.match(/The gem dealer in .*? requesting (.+?)\./i)[1]
    @cw_bounty_remaining = bounty_text.match(/You have been tasked to retrieve (\d+) (?:more )?of them/i)[1].to_i
    @cw_bounty_location = bounty_text.match(/The gem dealer in (.+?),/i)[1]

  elsif bounty_text =~ /task here from the (?:town|outpost) of (.+?)\.  The local .*(?:alchemist|healer|herbalist)/i
    @cw_bounty_task_type = :herb
    @cw_bounty_remaining = "Ask Healer for Details"
    @cw_bounty_location = bounty_text.match(/task here from the (?:town|outpost) of (.+?)\.  The local .*(?:alchemist|healer)/i)[1]
  # ###################FORAGE
  elsif bounty_text =~ /working on a concoction that requires (?:an?|a handful of|some)\s+(.+?)(?:\s+found\s+in|\.)/i &&
        bounty_text =~ /retrieve (\d+)\s+(?:more\s+)?sample(?:s)?/i
    @cw_bounty_task_type = :herbspecifics
    @cw_bounty_herb = bounty_text.match(/working on a concoction that requires (?:an?|a handful of|some)\s+(.+?)(?:\s+found\s+in|\.)/i)[1]
    @cw_bounty_remaining = bounty_text.match(/retrieve (\d+)\s+(?:more\s+)?sample(?:s)?/i)[1].to_i
    @cw_bounty_location = bounty_text.match(/found in (?:the )?(.+?) near/i)&.[](1) ||
                          bounty_text.match(/only grows in (?:the )?(.+?) near/i)&.[](1) ||
                          @cw_bounty_location
  elsif bounty_text =~ /concoction that requires (?:an?|some) (.+?) found/i && bounty_text =~ /found (?:in|on the) (?:the )?(.+?) near/i && bounty_text =~ /You have been tasked to retrieve (\d+) (?:more )?sample(?:s)?/i
    @cw_bounty_task_type = :herbspecifics
    @cw_bounty_herb = bounty_text.match(/concoction that requires (?:an?|some) (.+?) found/i)[1]
    @cw_bounty_remaining = bounty_text.match(/You have been tasked to retrieve (\d+) (?:more )?sample(?:s)?/i)[1].to_i
    @cw_bounty_location = bounty_text.match(/found (?:in|on the) (?:the )?(.+?) near/i)[1]

  elsif bounty_text =~ /The local furrier .* has an order to fill and wants our help/i && bounty_text =~ /of (.+?)\.  The local furrier/i
    @cw_bounty_task_type = :skin
    @cw_bounty_remaining = "Ask Furrier for Details"
    @cw_bounty_location = bounty_text.match(/of (.+?)\.  The local furrier/i)[1]
  # ###################SKINNING
  elsif bounty_text =~ /You have been tasked to retrieve (\d+) .* of at/i && bounty_text =~ /retrieve \d+ (.+?) of at least/i && bounty_text =~ /quality\ for.*?(?:in|on\ the)\s+(.+?)\.\s+You/i
    @cw_bounty_task_type = :skinspecifics
    @cw_bounty_skin = bounty_text.match(/retrieve \d+ (.+?) of at least/i)[1]
    @cw_bounty_remaining = bounty_text.match(/You have been tasked to retrieve (\d+) .*? (?:more )?of at/i)[1].to_i
    @cw_bounty_location = bounty_text.match(/quality\s+for.*?(?:in|on\ the)\s+(.+?)\.\s+You/i)[1]
  # ###################CREATURE
  elsif bounty_text =~ /It appears they have a creature problem/i && bounty_text =~ /(?:town|outpost) of ([^\.]+)\.\s+It/i
    @cw_bounty_task_type = :creature
    @cw_bounty_remaining = "Ask Guard for Details"
    @cw_bounty_location = bounty_text.match(/(?:town|outpost) of ([^\.]+)\.\s+It/i)[1]
  # ###################DANGEROUS
  elsif bounty_text =~ /hunt down and kill a particularly dangerous (.+?) that has/i && bounty_text =~ UberSuiteCreatures::BOUNTY_LOCATION_PATTERN
    @cw_bounty_task_type = :dangerous
    @cw_bounty_target_creature = bounty_text.match(/hunt down and kill a particularly dangerous (.+?) that has/i)[1]
    @cw_bounty_location = bounty_text.match(UberSuiteCreatures::BOUNTY_LOCATION_PATTERN)[1]
    @cw_bounty_kills_total = nil
    @cw_bounty_kills_remaining = nil
  # ###################KILL
  elsif bounty_text =~ /(?:tasked to|by) (?:.* )?(?:suppressing|suppress) (.+?) activity/i && bounty_text =~ /You need to kill (\d+)/i && bounty_text =~ UberSuiteCreatures::BOUNTY_LOCATION_PATTERN
    @cw_bounty_task_type = :kill
    @cw_bounty_target_creature = bounty_text.match(/(?:tasked to|by) (?:.* )?(?:suppressing|suppress) (.+?) activity/i)[1]
    @cw_bounty_remaining = bounty_text.match(/You need to kill (\d+)/i)[1].to_i
    @cw_bounty_location = bounty_text.match(UberSuiteCreatures::BOUNTY_LOCATION_PATTERN)[1]

  elsif bounty_text =~ /It appears (?:that a local resident|they need your help in tracking down some king of lost heirloom)/i && bounty_text =~ /(?:town|outpost) of ([^\.]+)\.\s+It/i
    @cw_bounty_task_type = :resident
    @cw_bounty_remaining = "Ask Guard for Details"
    @cw_bounty_location = bounty_text.match(/(?:town|outpost) of ([^\.]+)\.\s+It/i)[1]
  # ###################RESCUE
  elsif bounty_text =~ /rescue/i && bounty_text =~ /the child fleeing from an? (.+?) in/i && bounty_text =~ /(?:in|on the) (?:the )?(.+?) near/i
    @cw_bounty_task_type = :rescue
    @cw_bounty_target_creature = bounty_text.match(/the child fleeing from an? (.+?) in/i)[1]
    @cw_bounty_location = bounty_text.match(/(?:in|on the) (?:the )?(.+?) near/i)[1]

  elsif bounty_text =~ /(?:town|outpost) of (.+?)\.  It appears they need your help in tracking down some kind of lost heirloom/i
    @cw_bounty_task_type = :heirloom
    @cw_bounty_remaining = "Ask Guard for Details"
    @cw_bounty_location = bounty_text.match(/(?:town|outpost) of (.+?)\.  It appears they need your help in tracking down some kind of lost heirloom/i)[1]
  # ###################HEIRLOOM KILL
  elsif bounty_text =~ /tasked to recover (?:an|a pair of|a|some) (.+?) that/i &&
        bounty_text =~ /attacked by an? (.+?) (?:in the |in |on the )(.+?) (?: near)?/i &&
        bounty_text =~ /hunt down/i
    @cw_bounty_task_type = :heirloomkill
    @cw_bounty_heirloom = bounty_text.match(/tasked to recover (?:an|a pair of|a|some) (.+?) that/i)[1]
    creature_match = bounty_text.match(/attacked by an? (.+?) (?:in the |in |on the )(.+?) (?: near)?/i)
    @cw_bounty_target_creature = creature_match[1]
    @cw_bounty_location = creature_match[2]
  # ###################HEIRLOOM SEARCH
  elsif bounty_text =~ /tasked to recover (?:an|a pair of|a|some) (.+?) that/i &&
        bounty_text =~ /attacked by an? (.+?) (?:in the |in |on the )(.+?) (?: near)?/i &&
        bounty_text =~ /search/i
    @cw_bounty_task_type = :heirloomsearch
    @cw_bounty_heirloom = bounty_text.match(/tasked to recover (?:an|a pair of|a|some) (.+?) that/i)[1]
    creature_match = bounty_text.match(/attacked by an? (.+?) (?:in the |in |on the )(.+?) (?: near)?/i)
    @cw_bounty_target_creature = creature_match[1]
    @cw_bounty_location = creature_match[2]
  end
end

# @cw_bounty_target_creature holds the full captured phrase off the bounty
# text (e.g. "tattooed gigas berserker"), adjectives and all. For the
# "Kill" tasks specifically (where the whole point is finding and killing
# that creature) that's more than needed on a narrow panel row -- just the
# noun (the last word) reads the same at a glance and takes less space.
def UberSuiteCreatures.bounty_creature_noun(name)
  name.to_s.strip.split(/\s+/).last || name.to_s
end

def UberSuiteCreatures.bounty_task_line
  case @cw_bounty_task_type
  when :bandit
    "#{@cw_bounty_location} - Bandit"
  when :banditspecifics
    "#{@cw_bounty_location} - Bandit"
  when :escort
    "Escort - #{@cw_bounty_location}"
  when :gem
    "#{@cw_bounty_location} - Gem"
  when :gemspecifics
    "#{@cw_bounty_location} - Gem"
  when :herb
    "#{@cw_bounty_location} - Forage"
  when :herbspecifics
    "#{@cw_bounty_location} - Forage"
  when :skin
    "#{@cw_bounty_location} - Skin"
  when :skinspecifics
    "#{@cw_bounty_location} - Skin"
  when :creature
    "#{@cw_bounty_location} - Creature"
  when :kill
    "#{@cw_bounty_location} - Cull"
  when :dangerous
    "#{@cw_bounty_location} - Danger"
  when :resident
    "#{@cw_bounty_location} - Resident"
  when :rescue
    "#{@cw_bounty_location} - Rescue"
  when :heirloom
    "#{@cw_bounty_location} - Heirloom"
  when :heirloomkill
    "Find - #{@cw_bounty_heirloom}"
  when :heirloomsearch
    "Find - #{@cw_bounty_heirloom}"
  when :completeheirloom
    "Found - #{@cw_bounty_heirloom}"
  when :completeguard
    nil
  when :completerescue
    "Rescue Complete"
  when :rescuefailed
    "Rescue Failed"
  when :completeguild
    nil
  when :guildvisit
    "Guild"
  else
    "No Bounty"
  end
end

def UberSuiteCreatures.bounty_status_line
  case @cw_bounty_task_type
  when :bandit
    "#{@cw_bounty_remaining}"
  when :banditspecifics
    "Kill #{@cw_bounty_remaining} - Bandit"
  when :escort
    "Start - #{@cw_bounty_escort}"
  when :gem
    "#{@cw_bounty_remaining}"
  when :gemspecifics
    "Find #{@cw_bounty_remaining} - #{@cw_bounty_gem}"
  when :herb
    "#{@cw_bounty_remaining}"
  when :herbspecifics
    "Find #{@cw_bounty_remaining} - #{@cw_bounty_herb}"
  when :skin
    "#{@cw_bounty_remaining}"
  when :skinspecifics
    "Find #{@cw_bounty_remaining} - #{@cw_bounty_skin}"
  when :creature
    "#{@cw_bounty_remaining}"
  when :kill
    "Kill #{@cw_bounty_remaining} - #{UberSuiteCreatures.bounty_creature_noun(@cw_bounty_target_creature)}"
  when :dangerous
    "Kill - #{UberSuiteCreatures.bounty_creature_noun(@cw_bounty_target_creature)}"
  when :resident
    "#{@cw_bounty_remaining}"
  when :rescue
    "Kill - #{UberSuiteCreatures.bounty_creature_noun(@cw_bounty_target_creature)}"
  when :heirloom
    "#{@cw_bounty_remaining}"
  when :heirloomkill
    "Kill - #{UberSuiteCreatures.bounty_creature_noun(@cw_bounty_target_creature)}"
  when :heirloomsearch
    "Search Near - #{@cw_bounty_target_creature}"
  when :completeheirloom
    "Return Heirloom to Guard"
  when :completeguard
    "Report to Guard"
  when :completerescue
    if @cw_bounty_turnin_npc && !@cw_bounty_turnin_npc.empty?
      "Return Child to #{@cw_bounty_turnin_npc}"
    else
      "Return Child to Guard"
    end
  when :rescuefailed
    "Report Failure to Guild"
  when :completeguild
    "Report to Guild"
  when :guildvisit
    "Visit Guild"
  else
    ""
  end
end

def UberSuiteCreatures.bounty_state_signature
  [
    @cw_bounty_task_type,
    @cw_bounty_total,
    @cw_bounty_remaining,
    @cw_bounty_location,
    @cw_bounty_gem,
    @cw_bounty_skin,
    @cw_bounty_heirloom,
    @cw_bounty_target_creature,
    @cw_bounty_herb,
    @cw_bounty_turnin_npc
  ]
end

def UberSuiteCreatures.refresh_bounty_ui
  UberSuiteCreatures.parse_bounty_from_checkbounty
  UberSuiteCreatures.request_redraw
end

def UberSuiteCreatures.ask_bounty_and_sync(npc, use_put: false, timeout: 1.5, interval: 0.15)
  return false unless npc

  before = UberSuiteCreatures.bounty_state_signature
  ask_cmd = "ask ##{npc.id} about bounty"
  use_put ? put(ask_cmd) : fput(ask_cmd)

  changed = false
  deadline = Time.now + timeout
  loop do
    UberSuiteCreatures.refresh_bounty_ui
    if UberSuiteCreatures.bounty_state_signature != before
      changed = true
      break
    end
    break if Time.now >= deadline
    sleep interval
  end

  changed
end

def UberSuiteCreatures.bounty_action_line
  if @cw_bounty_task_type == :none
    return "In progress..." if @cw_guild_workflow_running
    return "Get New Bounty"
  end

  if [:herb, :herbspecifics].include?(@cw_bounty_task_type)
    return "In progress..." if @cw_herb_workflow_running
    return "Forage Workflow"
  end

  if [:gem, :gemspecifics].include?(@cw_bounty_task_type)
    return "In progress..." if @cw_gem_workflow_running
    return "Gem Workflow"
  end

  if [:guildvisit, :completeguild, :rescuefailed].include?(@cw_bounty_task_type)
    return "In progress..." if @cw_guild_workflow_running
    return "Complete Bounty"
  end

  if @cw_bounty_task_type == :skin
    return "In progress..." if @cw_furrier_workflow_running
    return "Go2 Furrier"
  end

  if @cw_bounty_task_type == :skinspecifics
    return "In progress..." if @cw_skin_workflow_running
    summary = UberSuiteCreatures.skin_inventory_breakdown
    required = @cw_bounty_remaining.to_i
    required = 1 if required < 1
    return "Turn In (#{summary[:singles]}s/#{summary[:bundles]}b, need #{required})"
  end

  if [:bandit, :creature, :resident, :heirloom, :completeguard, :completeheirloom, :completerescue].include?(@cw_bounty_task_type)
    return "In progress..." if @cw_guard_workflow_running
    return "Go2 Guard"
  end

  nil
end

def UberSuiteCreatures.bounty_action_cmd
  return "*cwguild" if @cw_bounty_task_type == :none
  return "*cwherb" if [:herb, :herbspecifics].include?(@cw_bounty_task_type)
  return "*cwgem" if [:gem, :gemspecifics].include?(@cw_bounty_task_type)
  return "*cwguild" if [:guildvisit, :completeguild, :rescuefailed].include?(@cw_bounty_task_type)
  return "*cwfurrier" if @cw_bounty_task_type == :skin
  return "*cwskin" if @cw_bounty_task_type == :skinspecifics
  return "*cwguard" if [:bandit, :creature, :resident, :heirloom, :completeguard, :completeheirloom, :completerescue].include?(@cw_bounty_task_type)

  nil
end

def UberSuiteCreatures.bounty_complete?
  [:completeguard, :completeguild, :completeheirloom, :completerescue].include?(@cw_bounty_task_type)
end

def UberSuiteCreatures.npc_is_invalid_turnin_target?(npc)
  return true unless npc

  status = npc.respond_to?(:status) ? npc.status.to_s.downcase : ""
  type = npc.respond_to?(:type) ? npc.type.to_s.downcase : ""
  name = npc.name.to_s.downcase

  return true if status =~ /dead|gone/
  return true if type =~ /companion|familiar|pet/
  return true if name =~ /\bfamiliar\b/
  return true if name =~ /\banimated\b/ && name !~ /animated slush/

  false
end

# A kill finishes in the background: until the script's exit handlers are
# done, Lich refuses to start another copy ("go2 is already running"), and
# running?() already says no. So wait for each one, but no more than 10 s,
# so a slow exit handler cannot hold the turn-in up for long.
def UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin
  stopped = Script.running
                  .find_all { |scr| scr && UberSuiteCreatures::BOUNTY_WORKFLOW_STOP_SCRIPTS.include?(scr.name.to_s.downcase) }
  stopped.each(&:kill)
  stopped.each { |scr| scr.join(10) if scr.respond_to?(:join) }
end

def UberSuiteCreatures.collect_all_inv_items(items = GameObj.inv, depth: 0, max_depth: 3)
  return [] if depth > max_depth

  result = []
  items.each do |item|
    next unless item

    result << item
    if item.respond_to?(:contents) && item.contents
      result.concat(collect_all_inv_items(item.contents, depth: depth + 1, max_depth: max_depth))
    end
  end
  result
end

def UberSuiteCreatures.heirloom_item_for_turnin
  heirloom_name = @cw_bounty_heirloom.to_s.strip
  return nil if heirloom_name.empty?

  UberSuiteCreatures.collect_all_inv_items.find { |i| UberSuiteCreatures.item_matches_bounty_name?(i.name.to_s, heirloom_name) }
end

def UberSuiteCreatures.get_heirloom_for_turnin
  item = UberSuiteCreatures.heirloom_item_for_turnin
  return unless item

  fput "get ##{item.id}"
end

def UberSuiteCreatures.find_guild_taskmaster
  GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name.to_s =~ /Guild Taskmaster|taskmaster/i }
end

def UberSuiteCreatures.prepare_turnin_hands
  put "stow all"
rescue StandardError
  nil
end

def UberSuiteCreatures.travel_for_bounty(target)
  unless Script.run("go2", target)
    respond "Creaturewindow: go2 did not start. Wait a moment, then press the bounty button again."
    return false
  end

  case target
  when /\Au(\d+)\z/
    uid = Regexp.last_match(1).to_i
    return true if Array(Room.current&.uid).include?(uid)
  when /\A\d+\z/
    return true if Room.current&.id == target.to_i
  else
    return true # go2 chooses the room for a map tag
  end

  respond "Creaturewindow: go2 did not reach #{target}. Check your location, then press the bounty button again."
  false
end

def UberSuiteCreatures.run_guild_bounty_workflow
  return if @cw_guild_workflow_running

  @cw_guild_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    return unless UberSuiteCreatures.travel_for_bounty("advguild")

    UberSuiteCreatures.prepare_turnin_hands

    npc = UberSuiteCreatures.find_origin_turnin_npc
    npc ||= UberSuiteCreatures.find_guild_taskmaster
    if npc
      UberSuiteCreatures.ask_bounty_and_sync(npc)
    else
      respond "Creaturewindow: could not find a valid guild bounty NPC here."
    end
  rescue StandardError => e
    respond "Creaturewindow guild workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_guild_workflow_running = false
    UberSuiteCreatures.refresh_bounty_ui
  end
end

def UberSuiteCreatures.find_advguard_npc
  if @cw_bounty_turnin_npc && !@cw_bounty_turnin_npc.to_s.empty?
    npc = GameObj.npcs.find do |n|
      n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name.to_s.downcase.include?(@cw_bounty_turnin_npc.to_s.downcase)
    end
    return npc if npc
  end

  npc = GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) &&
      n.name.to_s =~ /(?:^|\s)(?:town guard|gate guard|Baronial guard|Guard Corporal Rex|guard corporal rex|Guard Private Witlass|guard private witlass|Corporal Sleetwood|corporal sleetwood|sergeant|city guardsman|guardsmen|guardsman|sentry|tavernkeeper)\b/i
  end
  npc ||= GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name.to_s =~ /Guild Taskmaster|taskmaster/i }
  npc
end

def UberSuiteCreatures.hinterwilds_context?
  return true if @cw_bounty_location.to_s =~ /hinterwilds/i
  return true if checkbounty.to_s =~ /hinterwilds/i
  return true if checkarea.to_s =~ /hinterwilds/i
  return true if Room.current.title.to_s =~ /hinterwilds/i
  return true if @cw_last_location_probe.to_s =~ /hinterwilds/i

  false
rescue StandardError
  false
end

def UberSuiteCreatures.refresh_location_probe_for_guard
  line = dothistimeout("location", 3, /current location is/i)
  @cw_last_location_probe = line.to_s
  line
rescue StandardError
  nil
end

def UberSuiteCreatures.guard_go2_tag
  UberSuiteCreatures.refresh_location_probe_for_guard
  UberSuiteCreatures.hinterwilds_context? ? "advguard3" : "advguard"
end

def UberSuiteCreatures.find_current_turnin_npc
  GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) &&
      n.name.to_s =~ UberSuiteCreatures::BOUNTY_TURNIN_NPC_REGEX
  end
end

def UberSuiteCreatures.run_guard_bounty_workflow
  return if @cw_guard_workflow_running

  @cw_guard_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    return unless UberSuiteCreatures.travel_for_bounty(UberSuiteCreatures.guard_go2_tag)

    UberSuiteCreatures.prepare_turnin_hands

    UberSuiteCreatures.get_heirloom_for_turnin if @cw_bounty_task_type == :completeheirloom

    npc = UberSuiteCreatures.find_advguard_npc
    npc ||= UberSuiteCreatures.find_current_turnin_npc
    if npc
      UberSuiteCreatures.ask_bounty_and_sync(npc)
    else
      respond "Creaturewindow: could not find a valid bounty NPC here."
    end
  rescue StandardError => e
    respond "Creaturewindow guard workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_guard_workflow_running = false
    UberSuiteCreatures.refresh_bounty_ui
  end
end

def UberSuiteCreatures.find_furrier_npc
  GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) &&
      n.name.to_s =~ /furrier|fur trader|Bramblefist|Delosa|Dagresar|dwarven clerk|pelt.*clerk|hide.*clerk/i
  end
end

def UberSuiteCreatures.find_healer_bounty_npc
  GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) &&
      n.name.to_s =~ /alchemist|healer|herbalist|Sparkfinger|Maraene|Bumbleberry/i
  end
end

def UberSuiteCreatures.run_furrier_bounty_workflow
  return if @cw_furrier_workflow_running

  @cw_furrier_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    return unless UberSuiteCreatures.travel_for_bounty("furrier")

    UberSuiteCreatures.prepare_turnin_hands

    npc = UberSuiteCreatures.find_furrier_npc
    npc ||= UberSuiteCreatures.find_current_turnin_npc
    if npc
      UberSuiteCreatures.ask_bounty_and_sync(npc)
    else
      respond "Creaturewindow: could not find a valid furrier NPC here."
    end
  rescue StandardError => e
    respond "Creaturewindow furrier workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_furrier_workflow_running = false
    UberSuiteCreatures.refresh_bounty_ui
  end
end

def UberSuiteCreatures.run_skin_bounty_workflow
  return if @cw_skin_workflow_running

  unless @cw_bounty_task_type == :skinspecifics
    respond "Creaturewindow: no active skin-specific bounty."
    return
  end

  @cw_skin_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    return unless UberSuiteCreatures.travel_for_bounty("furrier")

    UberSuiteCreatures.prepare_turnin_hands

    npc = UberSuiteCreatures.find_furrier_npc
    npc ||= UberSuiteCreatures.find_current_turnin_npc
    unless npc
      respond "Creaturewindow: could not find a valid furrier NPC here."
      return
    end

    UberSuiteCreatures.sell_skins_to_npc(npc)
  rescue StandardError => e
    respond "Creaturewindow skin workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_skin_workflow_running = false
    UberSuiteCreatures.parse_bounty_from_checkbounty
    UberSuiteCreatures.request_redraw
  end
end
