# What a character set up in UberSuite, the name LODE was written under.

module Lode
  UBERSUITE = 'ubersuite_webui_frontend'.freeze
  # Not copied: the launcher's connector, a reconnect left waiting and the map
  # pictures' cache, all made again, and the art LODE brings its own copy of.
  UBERSUITE_SKIP = /\A(?:connector\.rb|reconnect.*|mapcache|(?:bw|full|hotbar|hotfull)\d+(?:line)?)\z/

  def self.ubersuite_open? = Script.running?(UBERSUITE)

  # This character's saved UberSuite settings, for a first start with none
  # of LODE's own. They are read and never written: UberSuite keeps its copy.
  # @return [Hash] a copy, or {} when there are none
  def self.ubersuite_settings
    old = Lich::Common::Settings.get_scoped_setting(CharSettings.active_scope, :settings, script_name: UBERSUITE)
    old.is_a?(Hash) ? Marshal.load(Marshal.dump(old)) : {}
  rescue StandardError => e
    msg "Your UberSuite settings could not be read (#{e.class}: #{e.message}), so LODE starts with its own defaults."
    {}
  end

  # Copies the art and saved verbs from data/ubersuite_webui, once for
  # the whole Lich folder. What data/lode already has is kept. Each piece is
  # copied beside its place and then renamed, so one cut short is not taken
  # for a whole one.
  # @return [Integer] how many files and folders were copied
  def self.bring_files_along(from = File.join(DATA_DIR, 'ubersuite_webui'), to = File.join(DATA_DIR, 'lode'))
    mark = File.join(to, 'from-ubersuite.txt')
    return 0 if !File.directory?(from) || File.exist?(mark)

    todo = Dir.children(from).reject { |name| UBERSUITE_SKIP.match?(name) || File.exist?(File.join(to, name)) }
    msg 'Copying the art from data/ubersuite_webui (first start only)...' unless todo.empty?
    FileUtils.mkdir_p(to)
    done = todo.count do |name|
      part = File.join(to, ".#{name}.#{Process.pid}.part")
      FileUtils.cp_r(File.join(from, name), part)
      File.rename(part, File.join(to, name))
      true
    rescue SystemCallError => e # another character's LODE may have brought it first
      FileUtils.rm_rf(part)
      File.exist?(File.join(to, name)) or raise e
      false
    end
    File.write(mark, "LODE copied its first art and verbs from data/ubersuite_webui. Delete this file to have it look there again.\n")
    done
  rescue SystemCallError => e
    msg "Could not copy everything from data/ubersuite_webui: #{e.message}. The next start tries again."
    0
  end
end
