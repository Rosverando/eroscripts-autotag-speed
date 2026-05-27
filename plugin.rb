# frozen_string_literal: true

# name: discourse-plugin-name
# about: TODO
# meta_topic_id: TODO
# version: 0.0.1
# authors: Discourse
# url: TODO
# required_version: 2.7.0

enabled_site_setting :plugin_name_enabled

module ::MyPluginModule
  PLUGIN_NAME = "discourse-plugin-name"
end
require 'json'
require_relative "lib/my_plugin_module/engine"


after_initialize do

    #hook into post create so we can parse funscript
    DiscourseEvent.on(:post_created) do |post, opts, user|
  begin

    #ignore any replies to a topic, we only need the first post of a topic on create
    if !post.is_first_post?
      return
    end

    #check if in free-scripts or paid-scripts abort if in neither
    #TODO check if these names are right
    if post.topic.category.name != "Free Scripts" && post.topic.category.name != "Paid Scripts"# or whatever name comes out for free/paid scripts
      return
    end

    #find the first funscript file attached
    upload = post.uploads.find do |u|
      u.original_filename.to_s.downcase.end_with?(".funscript")
    end

    if !upload?
      return
    end

    #read the funscript
    content =
      if Discourse.store.external?
        File.read(Discourse.store.download(upload).path)
      else
        File.read(Discourse.store.path_for(upload))
      end

    #parse json
    funscript = JSON.parse(content)

    #calculate max speed
    total_mm = 110 #handy stroke, arbitrary choice, should use the same stroke length the heatmap uses to calc max speed
    max_speed = 0
    last_item = nil
    funscript["actions"].each do |item|
      if last_item
        seconds_passed = (item["at"] - last_item["at"]) / 1000.0

        next if seconds_passed <= 0

        moved = (last_item["pos"] - item["pos"]).abs
        mm_moved = total_mm / 100.0 * moved

        speed = mm_moved / seconds_passed

        max_speed = [max_speed, speed].max
      end

      last_item = item
    end

    #dont add a tag if we couldnt calculate a max speed
    #edge case if someone uploads an empty funscript
    if max_speed == 0
      return
    end

    #round up to nearest hundred
    rounded = (max_speed / 100.0).ceil * 100

    tag = "max-speed-#{rounded}"

    #apply tag to topic, should be fine by name? as far as i could tell discourse topic names have to be unique
    DiscourseTagging.tag_topic_by_names(
      post.topic,
      Guardian.new(Discourse.system_user),
      [tag]
    )

  rescue => e
    Rails.logger.error(
      "couldnt autotag speed on #{post&.topic_id}"
    )

    Rails.logger.error(e.backtrace.join("\n"))
  end
end
end
