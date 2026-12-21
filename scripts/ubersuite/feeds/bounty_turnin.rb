# Turning a bounty in: gems, herbs, skins and heirlooms.

def UberSuiteCreatures.capture_bounty_origin_context
  @cw_bounty_origin_room_id ||= Room.current.id
  npc = GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name =~ UberSuiteCreatures::BOUNTY_TURNIN_NPC_REGEX
  end
  return unless npc

  @cw_bounty_origin_npc_id = npc.id
  @cw_bounty_origin_npc_noun = npc.noun
end

# The main loop runs with a different self than these module methods, so it
# must read and reset this state through them rather than through its own
# @cw_bounty_origin_* (which were always nil there).
def UberSuiteCreatures.bounty_origin_npc_id
  @cw_bounty_origin_npc_id
end

def UberSuiteCreatures.reset_bounty_origin_context!(room_id = nil)
  @cw_bounty_origin_room_id = room_id
  @cw_bounty_origin_npc_id = nil
  @cw_bounty_origin_npc_noun = nil
end

def UberSuiteCreatures.onslaught_state
  [@cw_onslaught_active, @cw_onslaught_location]
end

def UberSuiteCreatures.capture_herb_origin_context
  @cw_bounty_origin_room_id ||= Room.current.id
  npc = UberSuiteCreatures.find_healer_bounty_npc
  return unless npc

  @cw_bounty_origin_npc_id = npc.id
  @cw_bounty_origin_npc_noun = npc.noun
end

def UberSuiteCreatures.capture_gem_origin_context
  @cw_bounty_origin_room_id ||= Room.current.id
  npc = GameObj.npcs.find do |n|
    n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name =~ UberSuiteCreatures::GEM_TURNIN_NPC_REGEX
  end
  return unless npc

  @cw_bounty_origin_npc_id = npc.id
  @cw_bounty_origin_npc_noun = npc.noun
end

def UberSuiteCreatures.find_origin_turnin_npc
  npc = nil
  npc = GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.id == @cw_bounty_origin_npc_id } if @cw_bounty_origin_npc_id
  npc ||= GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.noun.to_s.casecmp(@cw_bounty_origin_npc_noun.to_s).zero? } if @cw_bounty_origin_npc_noun
  npc ||= GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name =~ UberSuiteCreatures::BOUNTY_TURNIN_NPC_REGEX }
  npc
end

def UberSuiteCreatures.find_origin_healer_npc
  npc = nil
  if @cw_bounty_origin_npc_id
    found_by_id = GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.id == @cw_bounty_origin_npc_id }
    npc = found_by_id if found_by_id && found_by_id.name.to_s =~ /alchemist|healer|herbalist|Sparkfinger|Maraene|Bumbleberry/i
  end
  if npc.nil? && @cw_bounty_origin_npc_noun
    found_by_noun = GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.noun.to_s.casecmp(@cw_bounty_origin_npc_noun.to_s).zero? }
    npc = found_by_noun if found_by_noun && found_by_noun.name.to_s =~ /alchemist|healer|herbalist|Sparkfinger|Maraene|Bumbleberry/i
  end
  npc ||= UberSuiteCreatures.find_healer_bounty_npc
  npc
end

def UberSuiteCreatures.current_herb_name
  herb = @cw_bounty_herb.to_s.dup
  herb.sub!(/\A(?:some|an?|a handful of)\s+/i, "")
  herb.sub!(/\s+found\s+in\s+.+\z/i, "")
  herb.sub!(/\s+that\s+only\s+grows\s+in\s+.+\z/i, "")
  herb.strip
end

def UberSuiteCreatures.current_zzherb_name
  UberSuiteCreatures.current_herb_name
end

def UberSuiteCreatures.current_herb_noun
  herb_name = UberSuiteCreatures.current_herb_name
  return "" if herb_name.empty?

  # forage.lic expects the base noun as a separate arg.
  herb_name.split(/\s+/).last.to_s.gsub(/[^a-zA-Z'-]/, "").downcase
end

def UberSuiteCreatures.current_herb_type_name
  herb_name = UberSuiteCreatures.current_herb_name
  return "" if herb_name.empty?

  # Confirmed live: zzherb's own catalog names are "<type> <leaf/frond/
  # etc.>" (e.g. "glassfern frond"), but the bounty text tacks on a
  # random leading color descriptor zzherb doesn't recognize at all
  # ("a stark white glassfern frond") -- neither the full descriptor nor
  # the bare trailing noun alone ("frond") matched its own "try:" list.
  # Taking just the last two words strips that leading color while
  # keeping the actual two-word catalog name intact.
  words = herb_name.split(/\s+/)
  words.last(2).join(" ").gsub(/[^a-zA-Z' -]/, "").downcase
end

def UberSuiteCreatures.herb_items_for_turnin
  herb_name = UberSuiteCreatures.current_herb_name.downcase
  return [] if herb_name.empty?

  UberSuiteCreatures.collect_all_inv_items.select { |i| i.name.to_s.downcase.include?(herb_name) }
end

def UberSuiteCreatures.held_herb_for_turnin
  herb_name = UberSuiteCreatures.current_herb_name.downcase
  return nil if herb_name.empty?

  [GameObj.left_hand, GameObj.right_hand].compact.find { |i| i.name.to_s.downcase.include?(herb_name) }
end

def UberSuiteCreatures.herb_count_on_hand
  UberSuiteCreatures.herb_items_for_turnin.inject(0) { |sum, item| sum + UberSuiteCreatures.item_stack_count(item) }
end

def UberSuiteCreatures.hand_in_herbs_to_npc(npc)
  return unless npc

  stalled_attempts = 0
  # Container contents stay cached until the container is looked at again,
  # so skip ids already handed over instead of trying to GET them again.
  handed_ids = []
  loop do
    held_herb = UberSuiteCreatures.held_herb_for_turnin
    unless held_herb
      herb_item = UberSuiteCreatures.herb_items_for_turnin.find { |i| !handed_ids.include?(i.id) }
      break unless herb_item

      result = dothistimeout("get ##{herb_item.id}", 4, /You remove|You pick up|You need a free hand|Get what|What were you referring to/i)
      if result.to_s =~ /need a free hand/i
        UberSuiteCreatures.prepare_turnin_hands
        result = dothistimeout("get ##{herb_item.id}", 4, /You remove|You pick up|You need a free hand|Get what|What were you referring to/i)
      end
      break if result.to_s =~ /Get what|What were you referring to/i

      held_herb = UberSuiteCreatures.held_herb_for_turnin || UberSuiteCreatures.find_item_in_hands_by_id(herb_item.id)
      break unless held_herb
    end

    before_count = item_stack_count(held_herb)
    give_result = dothistimeout(
      "give ##{held_herb.id} to ##{npc.id}",
      6,
      /collected all the samples|completed your task|I'll need \d+ more samples?|This looks perfect|What is it you're trying to give|moves out of your reach|You hand|accepts/i
    )
    break if give_result.to_s =~ /What is it you're trying to give|moves out of your reach/i
    # Every accepted sample says "This looks perfect ... I'll need N more
    # samples before I can finish my concoction", so only the final
    # "collected all the samples" reply means the task is done.
    break if give_result.to_s.match?(/collected all the samples|completed your task/i)
    still_held = find_item_in_hands_by_id(held_herb.id)
    accepted = give_result.to_s.match?(/I'll need \d+ more samples?|This looks perfect|You hand|accepts/i)
    if accepted || !still_held || item_stack_count(still_held) < before_count
      stalled_attempts = 0
      handed_ids << held_herb.id unless still_held
    else
      stalled_attempts += 1
      if stalled_attempts >= 2
        respond "Creaturewindow: herb hand-in stalled on ##{held_herb.id}; checking bounty."
        break
      end
    end
  end

  UberSuiteCreatures.ask_bounty_and_sync(npc)
end

def UberSuiteCreatures.go2_healer_room_for_turnin
  # "healer" was never a real go2 tag (go2.lic's own interesting-tags list
  # uses "npchealer") -- go2 silently fell through to some unrelated
  # fallback destination (observed landing at the advguard2 room) instead
  # of the actual healer NPC's room, confirmed against an Icemule Trace
  # Forage bounty that should have gone to Mirtag's cottage.
  #
  # hinterwilds_context? also reads @cw_last_location_probe, which is only
  # ever populated by refresh_location_probe_for_guard -- this method
  # never called it, so it was reading whatever that ivar last held
  # (possibly nothing this session, possibly a stale value from an
  # earlier Hinterwilds bounty, since @cw_* module ivars survive ;kill/
  # restart within the same Lich process). guard_go2_tag already refreshes
  # it first; do the same here so the check reflects the current room,
  # confirmed to be what sent an Icemule Trace bounty to advguard3 even
  # after the "healer" tag fix above and a full script restart.
  UberSuiteCreatures.refresh_location_probe_for_guard
  go2_target = UberSuiteCreatures.hinterwilds_context? ? "advguard3" : "npchealer"
  return false unless UberSuiteCreatures.travel_for_bounty(go2_target)

  UberSuiteCreatures.prepare_turnin_hands
  true
end

def UberSuiteCreatures.find_origin_gem_npc
  npc = nil
  if @cw_bounty_origin_npc_id
    found_by_id = GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.id == @cw_bounty_origin_npc_id }
    npc = found_by_id if found_by_id && found_by_id.name =~ UberSuiteCreatures::GEM_TURNIN_NPC_REGEX
  end
  npc ||= GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name =~ UberSuiteCreatures::GEM_TURNIN_NPC_REGEX }
  npc ||= GameObj.npcs.find { |n| n && !UberSuiteCreatures.npc_is_invalid_turnin_target?(n) && n.name =~ UberSuiteCreatures::BOUNTY_TURNIN_NPC_REGEX }
  npc
end

def UberSuiteCreatures.current_gem_name
  @cw_bounty_gem.to_s.strip
end

def UberSuiteCreatures.blocked_gemshop_room?
  current_uid_values = []
  if Room.current.respond_to?(:uid)
    current_uid_values = Array(Room.current.uid).compact.map { |u| u.to_s.sub(/\Au/i, "") }
  end

  return true if UberSuiteCreatures::BLOCKED_GEMSHOP_ROOM_IDS.include?(Room.current.id.to_i)
  return true if UberSuiteCreatures::BLOCKED_GEMSHOP_UIDS.any? { |uid| current_uid_values.include?(uid.to_s.sub(/\Au/i, "")) }
  return true if Room.current.title.to_s =~ UberSuiteCreatures::BLOCKED_GEMSHOP_TITLES

  false
end

def UberSuiteCreatures.goto_target_gemshop
  town = @cw_bounty_location.to_s.strip
  preferred = UberSuiteCreatures::GEMSHOP_UID_BY_TOWN[town]

  return false unless UberSuiteCreatures.travel_for_bounty(preferred || "gemshop")

  UberSuiteCreatures.prepare_turnin_hands
  true
end

def UberSuiteCreatures.normalize_bounty_item_name(name)
  name.to_s
      .downcase
      .gsub(/[^\w\s'-]/, " ")
      .gsub(/\A(?:a|an|some)\s+/, "")
      .gsub(/\A(?:piece|pieces|handful|handfuls|bundle|bundles)\s+of\s+/, "")
      .gsub(/\s+/, " ")
      .strip
end

def UberSuiteCreatures.item_text_for_bounty_match(item)
  parts = []
  parts << item.name.to_s if item.respond_to?(:name)
  parts << item.noun.to_s if item.respond_to?(:noun)
  parts << item.after_name.to_s if item.respond_to?(:after_name)
  parts << item.full_name.to_s if item.respond_to?(:full_name)
  parts.compact.join(" ")
rescue StandardError
  item.to_s
end

# Singular and plural spellings of one word, so "sapphire" and "sapphires"
# or "hide" and "hides" compare equal.
def UberSuiteCreatures.bounty_word_forms(word)
  w = word.to_s.downcase
  [w, w.sub(/es\z/, ""), w.sub(/s\z/, "")].reject(&:empty?).uniq
end

def UberSuiteCreatures.bounty_words_equal?(a, b)
  !(UberSuiteCreatures.bounty_word_forms(a) & UberSuiteCreatures.bounty_word_forms(b)).empty?
end

# True when every word of bounty_words appears as a whole word of text.
# Whole words only: substring matching let "opal" match an "opalescent
# cloak", "diamond" a "diamond-hilted dagger" and "blue sapphire" a
# "blue-dyed sapphire-studded vest".
def UberSuiteCreatures.bounty_words_in_text?(text, bounty_words)
  text_words = text.to_s.split(/[^\w'-]+/).reject(&:empty?)
  bounty_words.to_s.split(/\s+/).all? do |token|
    text_words.any? { |word| UberSuiteCreatures.bounty_words_equal?(word, token) }
  end
end

def UberSuiteCreatures.item_matches_bounty_name?(item_name, bounty_name)
  normalized_item = UberSuiteCreatures.normalize_bounty_item_name(item_name)
  normalized_bounty = UberSuiteCreatures.normalize_bounty_item_name(bounty_name)
  return false if normalized_item.empty? || normalized_bounty.empty?

  # Skin/material bounty descriptions often include a dropped adjective in inventory
  # (e.g. "niveous warg pelts" bounty vs "bundle of warg pelts" item).
  if (m = normalized_bounty.match(/\A\w+\s+(.+\b(?:pelt|pelts|skin|skins|scale|scales|plume|plumes|mane|manes|trunk|trunks|hide|hides)\b)\z/))
    return true if UberSuiteCreatures.bounty_words_in_text?(normalized_item, m[1])
  end

  UberSuiteCreatures.bounty_words_in_text?(normalized_item, normalized_bounty)
end

def UberSuiteCreatures.item_stack_count(item)
  if item.respond_to?(:quantity)
    qty = item.quantity.to_i
    return qty if qty > 0
  end
  if item.respond_to?(:count)
    qty = item.count.to_i
    return qty if qty > 0
  end
  if item.respond_to?(:stack_size)
    qty = item.stack_size.to_i
    return qty if qty > 0
  end
  if item.name.to_s =~ /\((\d+)\)\s*\z/
    qty = Regexp.last_match(1).to_i
    return qty if qty > 0
  end

  1
end

# Items inside containers, without the worn containers and gear themselves.
# A worn item can't be handed over or sold, and GET on it fails.
def UberSuiteCreatures.turnin_candidate_items
  worn_ids = GameObj.inv.to_a.compact.map(&:id)
  UberSuiteCreatures.collect_all_inv_items.reject { |i| worn_ids.include?(i.id) }
end

# The gem dealer buys "gems and jewelry", so a ring or barrette set with
# the bounty gem would be sold for coin without counting toward the task.
# A loose gem's noun is one of the bounty words ("sapphire" for "a blue
# sapphire", "star" for "a star of Tamzyrr"); a ring's noun is "ring".
def UberSuiteCreatures.gem_item_matches_bounty?(item, gem_name)
  return false if gem_name.to_s.strip.empty?

  item_text = UberSuiteCreatures.item_text_for_bounty_match(item)
  return UberSuiteCreatures.item_matches_bounty_name?(item_text, gem_name) if UberSuiteCreatures.gem_item_container?(item)

  item_type = item.respond_to?(:type) ? item.type.to_s : ""
  return false if item_type =~ /\b(?:jewelry|clothing|armor|weapon)\b/ && item_type !~ /\bgem\b/

  noun = item.respond_to?(:noun) ? item.noun.to_s.downcase.strip : ""
  unless noun.empty?
    bounty_words = UberSuiteCreatures.normalize_bounty_item_name(gem_name).split(/\s+/)
    return false unless bounty_words.any? { |word| UberSuiteCreatures.bounty_words_equal?(noun, word) }
  end

  UberSuiteCreatures.item_matches_bounty_name?(item_text, gem_name)
end

def UberSuiteCreatures.gem_items_for_turnin
  gem_name = UberSuiteCreatures.current_gem_name
  return [] if gem_name.empty?

  UberSuiteCreatures.turnin_candidate_items.select { |i| UberSuiteCreatures.gem_item_matches_bounty?(i, gem_name) }
end

def UberSuiteCreatures.gem_item_container?(item)
  item_name = item.name.to_s
  item_noun = item.noun.to_s
  item_after = item.respond_to?(:after_name) ? item.after_name.to_s : ""
  combined = "#{item_name} #{item_noun}".downcase

  (combined =~ /\b(?:bottle|jar|vial|flask)\b/i) ||
    item_after.downcase.include?("containing")
end

def UberSuiteCreatures.gem_count_on_hand
  UberSuiteCreatures.gem_items_for_turnin.inject(0) { |sum, item| sum + UberSuiteCreatures.item_stack_count(item) }
end

def UberSuiteCreatures.loose_gem_in_hands(excluding_id: nil)
  gem_name = UberSuiteCreatures.current_gem_name
  hands = [GameObj.left_hand, GameObj.right_hand].compact
  hands.find do |item|
    next false if excluding_id && item.id == excluding_id

    UberSuiteCreatures.gem_item_matches_bounty?(item, gem_name)
  end
end

def UberSuiteCreatures.find_item_in_hands_by_id(item_id)
  [GameObj.left_hand, GameObj.right_hand].compact.find { |item| item.id == item_id }
end

def UberSuiteCreatures.shake_gem_container_for_turnin(container_item)
  return nil unless container_item

  fput "get ##{container_item.id}" unless UberSuiteCreatures.find_item_in_hands_by_id(container_item.id)
  shake_result = dothistimeout(
    "shake ##{container_item.id}",
    4,
    /You give your .* a hard shake, causing|few times before you realize|You shake .* but nothing happens|You can't seem to get anything more out of/i
  )

  if shake_result =~ /You give your .* a hard shake, causing/i
    sleep 0.1
    return UberSuiteCreatures.loose_gem_in_hands(excluding_id: container_item.id)
  end

  nil
end

def UberSuiteCreatures.current_skin_name
  @cw_bounty_skin.to_s.strip
end

def UberSuiteCreatures.skin_items_for_turnin
  skin_name = UberSuiteCreatures.current_skin_name
  return [] if skin_name.empty?

  UberSuiteCreatures.turnin_candidate_items.select { |i| UberSuiteCreatures.item_matches_bounty_name?(i.name.to_s, skin_name) }
end

def UberSuiteCreatures.skin_count_on_hand
  UberSuiteCreatures.skin_items_for_turnin.inject(0) { |sum, item| sum + UberSuiteCreatures.item_stack_count(item) }
end

def UberSuiteCreatures.skin_inventory_breakdown
  # The bounty line is rebuilt on every redraw, and counting matches every
  # carried item's name against the bounty's (several ms with a full
  # inventory). The count only changes when the bounty's skin or the items
  # (their ids, names, or which are worn) change, so it is kept until then.
  key = [UberSuiteCreatures.current_skin_name, GameObj.inv.to_a.compact.map(&:id),
         UberSuiteCreatures.collect_all_inv_items.map { |i| [i.id, i.name] }]
  return @cw_skin_breakdown[1] if @cw_skin_breakdown && @cw_skin_breakdown[0] == key

  singles = 0
  bundles = 0

  UberSuiteCreatures.skin_items_for_turnin.each do |item|
    count = UberSuiteCreatures.item_stack_count(item)
    if item.name.to_s =~ /bundle of/i
      bundles += count
    else
      singles += count
    end
  end

  result = { singles: singles, bundles: bundles }
  @cw_skin_breakdown = [key, result]
  result
end

def UberSuiteCreatures.sell_skins_to_npc(npc)
  return unless npc

  target_count = @cw_bounty_remaining.to_i
  target_count = 1 if target_count < 1
  skin_ids = UberSuiteCreatures.skin_items_for_turnin.take(target_count).map(&:id)

  skin_ids.each do |skin_id|
    fput "get ##{skin_id}"
    fput "sell ##{skin_id}"
  end

  UberSuiteCreatures.ask_bounty_and_sync(npc, use_put: true)
end

def UberSuiteCreatures.sell_turnin_gem(item_id)
  dothistimeout("sell ##{item_id}", 5, UberSuiteCreatures::GEM_SELL_REPLY_REGEX).to_s.match?(UberSuiteCreatures::GEM_SELL_PAID_REGEX)
end

def UberSuiteCreatures.get_turnin_item(item_id)
  result = dothistimeout("get ##{item_id}", 4, UberSuiteCreatures::TURNIN_GET_REGEX)
  if result.to_s =~ /need a free hand/i
    UberSuiteCreatures.prepare_turnin_hands
    dothistimeout("get ##{item_id}", 4, UberSuiteCreatures::TURNIN_GET_REGEX)
  end
  5.times do
    held = UberSuiteCreatures.find_item_in_hands_by_id(item_id)
    return held if held

    sleep 0.1
  end
  nil
end

def UberSuiteCreatures.sell_gems_to_npc(npc)
  return unless npc

  target_count = @cw_bounty_remaining.to_i
  target_count = 1 if target_count < 1

  sold_count = 0
  # Container contents stay cached until the container is looked at again,
  # so a sold or refused id can still be listed; never pick one twice.
  tried_ids = []
  active_container_id = nil
  loop do
    break if sold_count >= target_count

    gem_item = active_container_id ? UberSuiteCreatures.find_item_in_hands_by_id(active_container_id) : nil
    gem_item ||= UberSuiteCreatures.gem_items_for_turnin.find { |i| !tried_ids.include?(i.id) }
    break unless gem_item

    if UberSuiteCreatures.gem_item_container?(gem_item)
      active_container_id = gem_item.id
      loose_gem = UberSuiteCreatures.shake_gem_container_for_turnin(gem_item)
      unless loose_gem
        # Empty, or nothing shook out: put it away and try the next source.
        tried_ids << gem_item.id
        active_container_id = nil
        UberSuiteCreatures.prepare_turnin_hands
        next
      end

      if UberSuiteCreatures.sell_turnin_gem(loose_gem.id)
        sold_count += 1
      else
        respond "Creaturewindow: the gem dealer did not buy ##{loose_gem.id}; stopping."
        UberSuiteCreatures.prepare_turnin_hands
        break
      end
    else
      active_container_id = nil
      tried_ids << gem_item.id
      stack_count = UberSuiteCreatures.item_stack_count(gem_item)
      next unless UberSuiteCreatures.get_turnin_item(gem_item.id)

      if UberSuiteCreatures.sell_turnin_gem(gem_item.id)
        sold_count += [stack_count, 1].max
      else
        respond "Creaturewindow: the gem dealer did not buy ##{gem_item.id}."
        UberSuiteCreatures.prepare_turnin_hands
      end
    end
  end

  UberSuiteCreatures.ask_bounty_and_sync(npc, use_put: true)
end

def UberSuiteCreatures.run_herb_bounty_workflow
  return if @cw_herb_workflow_running

  unless [:herb, :herbspecifics].include?(@cw_bounty_task_type)
    respond "Creaturewindow: no active herb-specific bounty."
    return
  end

  @cw_herb_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    needs_specifics = (@cw_bounty_task_type == :herb)
    needs_specifics ||= @cw_bounty_remaining.to_i < 1
    needs_specifics ||= UberSuiteCreatures.current_zzherb_name.empty?
    needs_specifics ||= @cw_bounty_origin_npc_id.nil?
    needs_specifics ||= @cw_bounty_origin_room_id.nil?

    if needs_specifics
      return unless UberSuiteCreatures.go2_healer_room_for_turnin

      healer_npc = UberSuiteCreatures.find_healer_bounty_npc
      unless healer_npc
        respond "Creaturewindow: could not find healer/alchemist for herb specifics."
        return
      end

      ask_result = dothistimeout("ask ##{healer_npc.id} about bounty", 8, /concoction that requires|retrieve \d+ samples|You have been tasked to retrieve/i)
      sleep 0.2 if ask_result.nil?

      # Give checkbounty a short window to reflect freshly asked specifics.
      8.times do
        UberSuiteCreatures.refresh_bounty_ui
        break if @cw_bounty_task_type == :herbspecifics
        sleep 0.2
      end
      @cw_bounty_origin_room_id = Room.current.id
      @cw_bounty_origin_npc_id = healer_npc.id
      @cw_bounty_origin_npc_noun = healer_npc.noun
    else
      UberSuiteCreatures.capture_herb_origin_context
    end

    unless @cw_bounty_task_type == :herbspecifics
      respond "Creaturewindow: could not fetch herb specifics from healer/alchemist."
      return
    end

    origin_room = @cw_bounty_origin_room_id || Room.current.id
    zzherb_name = UberSuiteCreatures.current_zzherb_name
    needed_count = @cw_bounty_remaining.to_i
    needed_count = 1 if needed_count < 1
    on_hand_count = UberSuiteCreatures.herb_count_on_hand
    find_count = [needed_count - on_hand_count, 0].max

    if running?("zzherb")
      respond "Creaturewindow: waiting for current zzherb run to finish..."
      sleep 0.2 while running?("zzherb")
    end

    unless File.exist?(File.join($script_dir, "zzherb.lic"))
      respond "Creaturewindow: zzherb.lic not found."
      return
    end

    staging_uid = UberSuiteCreatures::FORAGE_STAGING_UID_BY_LOCATION[@cw_bounty_location.to_s.strip.downcase]
    if staging_uid && find_count > 0
      return unless UberSuiteCreatures.travel_for_bounty(staging_uid)
    end

    if zzherb_name.empty?
      respond "Creaturewindow: no herb name parsed from bounty."
    elsif find_count > 0
      # zzherb accepts one arg string: "<herbname> <qty> [location optional]"
      Script.run("zzherb", %{#{zzherb_name} #{find_count}})
      sleep 0.2 while running?("zzherb")

      # Fallback for herb tags that require a determiner in Room.tags.
      if UberSuiteCreatures.herb_count_on_hand < needed_count
        alt_name = "some #{zzherb_name}"
        Script.run("zzherb", %{#{alt_name} #{find_count}})
        sleep 0.2 while running?("zzherb")
      end

      # Fallback for bounty text with a random leading color descriptor
      # zzherb's own catalog doesn't know about ("a stark white glassfern
      # frond" -- confirmed live zzherb only recognizes "glassfern frond"
      # on its own, and neither of the two attempts above nor the bare
      # noun below matched it).
      if UberSuiteCreatures.herb_count_on_hand < needed_count
        type_name = UberSuiteCreatures.current_herb_type_name
        if !type_name.empty? && type_name != zzherb_name.downcase
          Script.run("zzherb", %{#{type_name} #{find_count}})
          sleep 0.2 while running?("zzherb")
        end
      end

      # Additional fallback for herbs where scripts key off the base noun.
      if UberSuiteCreatures.herb_count_on_hand < needed_count
        noun_name = UberSuiteCreatures.current_herb_noun
        unless noun_name.empty?
          Script.run("zzherb", %{#{noun_name} #{find_count}})
          sleep 0.2 while running?("zzherb")
        end
      end
    end

    sleep 0.2 while running?("zzherb")

    if Room.current.id != origin_room
      return unless UberSuiteCreatures.travel_for_bounty(origin_room.to_s)

      UberSuiteCreatures.prepare_turnin_hands
    end

    npc = UberSuiteCreatures.find_origin_healer_npc
    if npc
      UberSuiteCreatures.hand_in_herbs_to_npc(npc)
    else
      respond "Creaturewindow: turn-in NPC not found in origin room, heading to healer room."
      return unless UberSuiteCreatures.go2_healer_room_for_turnin

      healer_npc = UberSuiteCreatures.find_origin_healer_npc
      if healer_npc
        UberSuiteCreatures.hand_in_herbs_to_npc(healer_npc)
      else
        respond "Creaturewindow: could not find turn-in NPC in healer room."
      end
    end
  rescue StandardError => e
    respond "Creaturewindow herb workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_herb_workflow_running = false
    UberSuiteCreatures.parse_bounty_from_checkbounty
    UberSuiteCreatures.request_redraw
  end
end

def UberSuiteCreatures.run_gem_bounty_workflow
  return if @cw_gem_workflow_running

  unless [:gem, :gemspecifics].include?(@cw_bounty_task_type)
    respond "Creaturewindow: no active gem bounty."
    return
  end

  @cw_gem_workflow_running = true
  begin
    UberSuiteCreatures.stop_active_nonhidden_scripts_for_turnin

    UberSuiteCreatures.capture_gem_origin_context

    return unless UberSuiteCreatures.goto_target_gemshop

    if UberSuiteCreatures.blocked_gemshop_room?
      respond "Creaturewindow: blocked gemshop detected; aborting gem workflow."
      return
    end

    npc = UberSuiteCreatures.find_origin_gem_npc
    unless npc
      respond "Creaturewindow: could not find gem dealer in gemshop."
      return
    end

    UberSuiteCreatures.ask_bounty_and_sync(npc)

    unless @cw_bounty_task_type == :gemspecifics
      respond "Creaturewindow: could not fetch gem specifics from gem dealer."
      return
    end

    required = @cw_bounty_remaining.to_i
    required = 1 if required < 1
    on_hand = UberSuiteCreatures.gem_count_on_hand

    if on_hand < required
      if running?("eloot")
        respond "Creaturewindow: waiting for current eloot run to finish..."
        sleep 0.2 while running?("eloot")
      end

      unless File.exist?(File.join($script_dir, "eloot.lic"))
        respond "Creaturewindow: eloot.lic not found."
        return
      end

      Script.run("eloot", "bounty")
      sleep 0.2 while running?("eloot")

      # eloot can move you; return to the correct gemshop before selling.
      return unless UberSuiteCreatures.goto_target_gemshop

      if UberSuiteCreatures.blocked_gemshop_room?
        respond "Creaturewindow: blocked gemshop detected after eloot; aborting."
        return
      end
      npc = UberSuiteCreatures.find_origin_gem_npc
      unless npc
        respond "Creaturewindow: could not find gem dealer after eloot run."
        return
      end
    else
      respond "Creaturewindow: found #{on_hand} matching gems on hand; skipping eloot bounty."
    end

    UberSuiteCreatures.sell_gems_to_npc(npc)
  rescue StandardError => e
    respond "Creaturewindow gem workflow error: #{e.class} - #{e.message}"
  ensure
    @cw_gem_workflow_running = false
    UberSuiteCreatures.refresh_bounty_ui
  end
end

def UberSuiteCreatures.completed_amount
  return 0 unless @cw_bounty_total
  @cw_bounty_total - (@cw_bounty_remaining || 0)
end
