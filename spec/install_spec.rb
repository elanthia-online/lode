# frozen_string_literal: true

require 'tmpdir'
require 'fileutils'
require 'json'
require 'digest'
require 'open3'
require 'rbconfig'

LODE_CODE = ENV.fetch('LODE_ROOT', File.expand_path('..', __dir__))
require File.join(LODE_CODE, 'lib', 'lich_lode', 'install')

RSpec.describe LichLode::Install do
  around do |example|
    Dir.mktmpdir('lode-install') do |dir|
      @tmp = dir
      example.run
    end
  end

  def lich(name = 'Lich5', version: '5.28.0')
    dir = File.join(@tmp, name)
    FileUtils.mkdir_p([File.join(dir, 'scripts'), File.join(dir, 'lib'), File.join(dir, 'data')])
    File.write(File.join(dir, 'lich.rbw'), '')
    File.write(File.join(dir, 'lib', 'version.rb'), "LICH_VERSION = '#{version}'\n") if version
    dir
  end

  def payload(version: '1.0.0', files: { 'lode.lic' => 'script', 'lode/main.rb' => 'main', 'lode/old.rb' => 'old' })
    dir = Dir.mktmpdir("payload-#{version}-", @tmp)
    FileUtils.mkdir_p(File.join(dir, 'lode'))
    files.each do |rel, bytes|
      path = File.join(dir, rel)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, bytes)
    end
    File.write(File.join(dir, 'lode/version.rb'), "VERSION = '#{version}'\n") unless files.key?('lode/version.rb')
    File.write(File.join(dir, 'lode.lic'), "=begin\nRequired: Lich >= 5.28.0\n=end\n") if files.key?('lode.lic')
    dir
  end

  def manifest_path(dir)
    File.join(dir, 'scripts', 'lode', '.install-manifest.json')
  end

  def record(dir, files, version: '0.9.0')
    FileUtils.mkdir_p(File.dirname(manifest_path(dir)))
    File.write(manifest_path(dir), JSON.generate('version' => version, 'files' => files))
  end

  def replaced(dir)
    Dir.glob(File.join(dir, 'data', 'lode', 'replaced', '**', '*')).select { |path| File.file?(path) }
  end

  describe 'payload metadata' do
    it 'declares and lists only the two sorted payload entries' do
      root = payload(files: { 'lode.lic' => 's', 'lode/z.rb' => 'z', 'lode/a.rb' => 'a', 'lode/.install-manifest.json' => 'x' })
      expect(described_class::PAYLOAD).to eq(%w[lode.lic lode])
      expect(described_class.payload_files(root)).to eq(%w[lode.lic lode/a.rb lode/version.rb lode/z.rb])
    end

    it 'reads version and case-insensitive Lich requirement from the payload' do
      root = payload
      expect(described_class.version(root)).to eq('1.0.0')
      expect(described_class.required_lich(root)).to eq('5.28.0')
    end
  end

  describe '.find_lich' do
    it 'uses explicit path before the environment and validates it' do
      a = lich('A')
      b = lich('B')
      expect(described_class.find_lich(explicit: a, env: b, candidates: [])).to eq(File.expand_path(a))
      expect(described_class.find_lich(env: b, candidates: [])).to eq(File.expand_path(b))
      expect { described_class.find_lich(explicit: @tmp, candidates: []) }.to raise_error(described_class::Error)
    end

    it 'finds one candidate and rejects zero or ambiguous candidates' do
      a = lich('A')
      b = lich('B')
      expect(described_class.find_lich(env: nil, candidates: [a])).to eq(File.expand_path(a))
      expect { described_class.find_lich(env: nil, candidates: []) }.to raise_error(described_class::Error, /no Lich/)
      expect { described_class.find_lich(env: nil, candidates: [a, b]) }.to raise_error(described_class::Error, /several/)
    end
  end

  describe 'Lich version support' do
    it 'accepts a required-version beta and rejects older or unknown installs' do
      root = payload
      beta = lich('beta', version: '5.28.0-beta.0')
      # The required release is treated as the boundary for its beta builds.
      expect(described_class.lich_supported?(beta, root)).to be(true)
      expect(described_class.lich_supported?(lich('old', version: '5.27.9'), root)).to be(false)
      expect(described_class.lich_supported?(lich('unknown', version: nil), root)).to be_nil
    end
  end

  describe '.install' do
    it 'copies payload, writes its digests, and leaves protected data and UberSuite files alone' do
      dir = lich
      data = File.join(dir, 'data')
      FileUtils.mkdir_p(File.join(data, 'ubersuite_webui'))
      File.write(File.join(data, 'lich.db3'), 'db')
      File.write(File.join(data, 'ubersuite_webui', 'state'), 'ui')
      scripts = File.join(dir, 'scripts')
      File.write(File.join(scripts, 'ubersuite_webui_frontend.lic'), 'frontend')
      result = described_class.install(dir, root: payload)
      expect(result).to include(version: '1.0.0', copied: a_collection_including('lode.lic', 'lode/main.rb'))
      expect(JSON.parse(File.read(manifest_path(dir)))['files']['lode/main.rb']).to eq(Digest::SHA256.hexdigest('main'))
      expect(File.read(File.join(data, 'lich.db3'))).to eq('db')
      expect(File.read(File.join(data, 'ubersuite_webui', 'state'))).to eq('ui')
      expect(File.read(File.join(scripts, 'ubersuite_webui_frontend.lic'))).to eq('frontend')
    end

    it 'rejects a non-Lich directory before changing it' do
      root = payload
      before = Dir.children(@tmp)
      expect { described_class.install(@tmp, root: root) }.to raise_error(described_class::Error)
      expect(Dir.children(@tmp)).to eq(before)
    end

    it 'removes stale manifest files and empty folders while preserving unrecorded files' do
      dir = lich
      FileUtils.mkdir_p(File.join(dir, 'scripts', 'lode', 'deep'))
      File.write(File.join(dir, 'scripts', 'lode', 'deep', 'stale.rb'), 'stale')
      File.write(File.join(dir, 'scripts', 'lode', 'deep', 'player.rb'), 'player')
      record(dir, { 'lode/deep/stale.rb' => Digest::SHA256.hexdigest('stale') })
      result = described_class.install(dir, root: payload(files: { 'lode.lic' => 'new' }))
      expect(result[:removed]).to eq(['lode/deep/stale.rb'])
      expect(File.exist?(File.join(dir, 'scripts', 'lode', 'deep', 'stale.rb'))).to be(false)
      expect(File.read(File.join(dir, 'scripts', 'lode', 'deep', 'player.rb'))).to eq('player')
    end

    it 'backs up edited replaced and removed files byte-for-byte, but not unchanged files' do
      dir = lich
      root = payload
      described_class.install(dir, root: root)
      File.binwrite(File.join(dir, 'scripts', 'lode', 'main.rb'), "player\x00edit")
      File.binwrite(File.join(dir, 'scripts', 'lode', 'old.rb'), 'changed-old')
      result = described_class.install(dir, root: payload(version: '1.1.0', files: { 'lode.lic' => 'script2', 'lode/main.rb' => 'main2' }))
      expect(result[:saved].size).to eq(2)
      expect(result[:saved]).to all(satisfy { |path| File.absolute_path(path) == path })
      expect(replaced(dir).map { |path| File.binread(path) }).to match_array(["player\x00edit", 'changed-old'])
      expect(result[:removed]).to eq(['lode/old.rb'])
    end

    it 'saves an untracked collision and does not back up a file already equal to the new payload' do
      dir = lich
      FileUtils.mkdir_p(File.join(dir, 'scripts', 'lode'))
      File.write(File.join(dir, 'scripts', 'lode/main.rb'), 'player')
      File.write(File.join(dir, 'scripts', 'lode/old.rb'), 'main')
      result = described_class.install(dir, root: payload(files: { 'lode.lic' => 'script', 'lode/main.rb' => 'main' }))
      expect(result[:saved].size).to eq(1)
      expect(File.binread(result[:saved].first)).to eq('player')
    end

    it 'never overwrites backups made during two installs in the same second' do
      dir = lich
      FileUtils.mkdir_p(File.join(dir, 'scripts', 'lode'))
      File.write(File.join(dir, 'scripts', 'lode/main.rb'), 'edit one')
      described_class.install(dir, root: payload)
      File.write(File.join(dir, 'scripts', 'lode/main.rb'), 'edit two')
      described_class.install(dir, root: payload(version: '1.1.0'))
      expect(replaced(dir).map { |path| File.binread(path) }).to match_array(['edit one', 'edit two'])
      expect(replaced(dir).map { |path| File.expand_path(path) }.uniq.size).to eq(2)
    end

    it 'treats malformed and wrong-shape manifests as untrusted and backs up collisions' do
      [ '{', JSON.generate('files' => []), JSON.generate('files' => { 'lode/main.rb' => 7 }) ].each do |raw|
        dir = lich("bad-#{raw.hash}")
        FileUtils.mkdir_p(File.join(dir, 'scripts', 'lode'))
        File.write(manifest_path(dir), raw)
        File.write(File.join(dir, 'scripts', 'lode/main.rb'), 'player')
        result = described_class.install(dir, root: payload)
        expect(result[:saved].size).to eq(1)
        expect(File.binread(result[:saved].first)).to eq('player')
      end
    end

    it 'ignores traversal and absolute entries from a manifest' do
      dir = lich
      outside = File.join(@tmp, 'outside')
      File.write(outside, 'safe')
      paths = ['../outside', '/absolute', 'lode/../../outside', 'C:/outside', 'lode\\escape']
      record(dir, paths.to_h { |path| [path, Digest::SHA256.hexdigest('anything')] })
      expect(described_class.check(dir)[:missing]).to be_empty
      expect { described_class.install(dir, root: payload) }.not_to raise_error
      expect { described_class.uninstall(dir) }.not_to raise_error
      expect(File.read(outside)).to eq('safe')
    end

    it 'keeps the old manifest readable after a mid-copy failure and can retry' do
      dir = lich
      described_class.install(dir, root: payload)
      old = File.read(manifest_path(dir))
      failing = payload(version: '2.0.0')
      calls = 0
      allow(FileUtils).to receive(:cp).and_wrap_original do |method, *args|
        calls += 1
        raise IOError, 'copy interrupted' if calls == 2

        method.call(*args)
      end
      expect { described_class.install(dir, root: failing) }.to raise_error(IOError)
      expect(File.read(manifest_path(dir))).to eq(old)
      expect { described_class.install(dir, root: failing) }.not_to raise_error
      expect(JSON.parse(File.read(manifest_path(dir)))['version']).to eq('2.0.0')
    end
  end

  describe "what must never be lost" do
    it "does not keep a copy of a file that already equals the new one" do
      dir = lich
      FileUtils.mkdir_p(File.join(dir, "scripts", "lode"))
      File.write(File.join(dir, "scripts", "lode/main.rb"), "main")
      expect(described_class.install(dir, root: payload)[:saved]).to be_empty
      expect(File.exist?(File.join(dir, "data", "lode"))).to be(false)
    end

    it "returns absolute paths when the Lich folder is given as a relative one" do
      dir = lich
      File.write(File.join(dir, "scripts", "lode.lic"), "mine")
      saved = Dir.chdir(@tmp) { described_class.install("Lich5", root: payload)[:saved] }
      expect(saved).to all(start_with(File.realpath(@tmp)).or(start_with(@tmp)))
      expect(File.read(saved.first)).to eq("mine")
    end

    it "leaves no half-copied file behind when a copy fails" do
      dir = lich
      allow(FileUtils).to receive(:cp) do |_, target|
        File.write(target, "ha")
        raise IOError, "copy interrupted"
      end
      expect { described_class.install(dir, root: payload) }.to raise_error(IOError)
      expect(Dir.glob("**/*", base: File.join(dir, "scripts")).select { |f| File.file?(File.join(dir, "scripts", f)) }).to be_empty
    end

    it "leaves the installed version whole when a copy fails during an update" do
      dir = lich
      described_class.install(dir, root: payload)
      tree = lambda do
        files = Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).select { |f| File.file?(File.join(dir, f)) }
        files.to_h { |f| [f, File.binread(File.join(dir, f))] }
      end
      before = tree.call
      newer = payload(version: "2.0.0", files: { "lode.lic" => "s2", "lode/a.rb" => "a2", "lode/main.rb" => "main2" })
      calls = 0
      allow(FileUtils).to receive(:cp).and_wrap_original do |method, *args|
        raise IOError, "disk full" if (calls += 1) == 4

        method.call(*args)
      end
      expect { described_class.install(dir, root: newer) }.to raise_error(IOError)
      expect(tree.call).to eq(before)
    end

    it "never deletes a file outside LODE that a manifest names" do
      dir = lich
      victims = { "../data/lich.db3" => "db", "ubersuite_webui_frontend.lic" => "old suite", "../outside" => "x", "lode/../other.lic" => "y" }
      victims.each { |rel, text| File.write(File.expand_path(rel, File.join(dir, "scripts")), text) }
      named = victims.transform_values { |text| Digest::SHA256.hexdigest(text) }
      record(dir, named)
      expect(described_class.install(dir, root: payload)[:removed]).to be_empty
      record(dir, named)
      expect(described_class.uninstall(dir)).to be_empty
      victims.each { |rel, text| expect(File.read(File.expand_path(rel, File.join(dir, "scripts")))).to eq(text) }
    end
  end

  describe 'swapping the new files in' do
    def tree(dir)
      files = Dir.glob('**/*', File::FNM_DOTMATCH, base: dir).select { |f| File.file?(File.join(dir, f)) }
      files.to_h { |f| [f, File.binread(File.join(dir, f))] }
    end

    let(:newer) { payload(version: '2.0.0', files: { 'lode.lic' => 's2', 'lode/a.rb' => 'a2', 'lode/main.rb' => 'main2' }) }

    it 'puts back the files already swapped when a later rename fails' do
      dir = lich
      described_class.install(dir, root: payload)
      before = tree(dir)
      allow(described_class).to receive(:sleep)
      allow(File).to receive(:rename).and_wrap_original do |rename, from, to|
        raise Errno::EACCES, to if from.end_with?('.new-part') && to.end_with?('lode/main.rb')

        rename.call(from, to)
      end
      expect { described_class.install(dir, root: newer) }.to raise_error(Errno::EACCES)
      expect(tree(dir)).to eq(before)
      RSpec::Mocks.space.proxy_for(File).reset
      expect(described_class.install(dir, root: newer)[:version]).to eq('2.0.0')
      expect(described_class.check(dir)).to eq(version: '2.0.0', missing: [], changed: [])
    end

    it 'tries a rename again when the file is held for a moment' do
      dir = lich
      held = 2
      allow(described_class).to receive(:sleep)
      allow(File).to receive(:rename).and_wrap_original do |rename, from, to|
        raise Errno::EACCES, to if to.end_with?('lode/main.rb') && (held -= 1) >= 0

        rename.call(from, to)
      end
      expect(described_class.install(dir, root: payload)[:version]).to eq('1.0.0')
      expect(described_class).to have_received(:sleep).twice
      expect(File.read(File.join(dir, 'scripts', 'lode', 'main.rb'))).to eq('main')
    end

    it 'keeps a file whose name changes only in its letter case' do
      dir = lich
      described_class.install(dir, root: payload(files: { 'lode.lic' => 's', 'lode/story/Parser.rb' => 'one' }))
      result = described_class.install(dir, root: payload(version: '2.0.0', files: { 'lode.lic' => 's', 'lode/story/parser.rb' => 'two' }))
      story = File.join(dir, 'scripts', 'lode', 'story')
      expect(result[:removed]).to eq(['lode/story/Parser.rb'])
      expect(File.read(File.join(story, 'parser.rb'))).to eq('two')
      expect(Dir.children(story).size).to eq(1)
      expect(described_class.check(dir)).to eq(version: '2.0.0', missing: [], changed: [])
    end

    it 'installs a version where a file became a folder, and back' do
      dir = lich
      flat = payload(files: { 'lode.lic' => 's', 'lode/story' => 'a file' })
      deep = payload(version: '2.0.0', files: { 'lode.lic' => 's', 'lode/story/parser.rb' => 'in a folder' })
      described_class.install(dir, root: flat)
      described_class.install(dir, root: deep)
      expect(File.read(File.join(dir, 'scripts', 'lode', 'story', 'parser.rb'))).to eq('in a folder')
      described_class.install(dir, root: flat)
      expect(File.read(File.join(dir, 'scripts', 'lode', 'story'))).to eq('a file')
      expect(described_class.check(dir)).to include(missing: [], changed: [])
    end

    it 'marks the folder busy while it swaps, and never leaves the mark' do
      dir = lich
      mark = File.join(dir, 'scripts', 'lode', '.installing')
      seen = []
      allow(File).to receive(:rename).and_wrap_original do |rename, *args|
        seen << File.exist?(mark)
        rename.call(*args)
      end
      described_class.install(dir, root: payload)
      expect(seen).to all(be(true))
      expect(seen).not_to be_empty
      expect(File.exist?(mark)).to be(false)
      allow(FileUtils).to receive(:cp).and_raise(IOError)
      expect { described_class.install(dir, root: newer) }.to raise_error(IOError)
      expect(File.exist?(mark)).to be(false)
    end
  end

  describe "inside a Lich started with its own folders" do
    it "installs into that Lich's scripts folder and keeps copies in its data folder" do
      dir = lich
      scripts = File.join(@tmp, 'my scripts')
      data = File.join(@tmp, 'my data')
      FileUtils.mkdir_p([scripts, data])
      File.write(File.join(scripts, 'lode.lic'), 'mine')
      stub_const('LICH_DIR', dir)
      stub_const('SCRIPT_DIR', scripts)
      stub_const('DATA_DIR', data)
      saved = described_class.install(dir, root: payload)[:saved]
      expect(File.read(File.join(scripts, 'lode', 'main.rb'))).to eq('main')
      expect(File.exist?(File.join(dir, 'scripts', 'lode'))).to be(false)
      expect(saved.size).to eq(1)
      expect(saved.first).to start_with(File.expand_path(File.join(data, 'lode', 'replaced')))
      expect(described_class.check(dir)).to eq(version: '1.0.0', missing: [], changed: [])
      expect(described_class.uninstall(dir)).to include('lode.lic', 'lode/main.rb')
      expect(File.exist?(File.join(scripts, 'lode.lic'))).to be(false)
    end

    it 'uses the usual folders for any other Lich directory' do
      dir = lich
      stub_const('LICH_DIR', lich('Other'))
      stub_const('SCRIPT_DIR', File.join(@tmp, 'elsewhere'))
      stub_const('DATA_DIR', File.join(@tmp, 'elsewhere-data'))
      described_class.install(dir, root: payload)
      expect(File.read(File.join(dir, 'scripts', 'lode', 'main.rb'))).to eq('main')
      expect(File.exist?(File.join(@tmp, 'elsewhere'))).to be(false)
    end

    it 'says to restart an open LODE after an update, and only then' do
      dir = lich
      stub_const('Script', double(running?: true))
      allow(Kernel).to receive(:respond)
      described_class.install(dir, root: payload)
      described_class.install(dir, root: payload)
      expect(Kernel).not_to have_received(:respond)
      described_class.install(dir, root: payload(version: '2.0.0'))
      expect(Kernel).to have_received(:respond).with(/LODE 2\.0\.0 is installed\. Close LODE and start it again/).once
      stub_const('Script', double(running?: false))
      described_class.install(dir, root: payload(version: '3.0.0'))
      expect(Kernel).to have_received(:respond).once
    end
  end

  describe '.uninstall' do
    it 'removes only manifest-listed files and manifest, preserving unrecorded files and data' do
      dir = lich
      described_class.install(dir, root: payload)
      File.write(File.join(dir, 'scripts', 'lode', 'player.rb'), 'player')
      File.write(File.join(dir, 'data', 'keep'), 'keep')
      expect(described_class.uninstall(dir)).to include('lode.lic', 'lode/main.rb')
      expect(File.exist?(manifest_path(dir))).to be(false)
      expect(File.read(File.join(dir, 'scripts', 'lode', 'player.rb'))).to eq('player')
      expect(File.read(File.join(dir, 'data', 'keep'))).to eq('keep')
    end

    it 'backs up changed files and refuses an absent or malformed manifest' do
      dir = lich
      described_class.install(dir, root: payload)
      File.binwrite(File.join(dir, 'scripts', 'lode/main.rb'), "mine\x00")
      described_class.uninstall(dir)
      expect(File.binread(replaced(dir).first)).to eq("mine\x00")
      bad = lich('bad')
      FileUtils.mkdir_p(File.dirname(manifest_path(bad)))
      File.write(manifest_path(bad), '{')
      expect { described_class.uninstall(bad) }.to raise_error(described_class::Error)
    end

    it 'ignores hostile manifest paths and leaves their targets untouched' do
      dir = lich
      outside = File.join(@tmp, 'outside-uninstall')
      File.write(outside, 'safe')
      record(dir, { '../outside-uninstall' => Digest::SHA256.hexdigest('safe') })
      expect { described_class.uninstall(dir) }.not_to raise_error
      expect(File.read(outside)).to eq('safe')
    end
  end

  describe '.check' do
    it 'reports missing and changed paths and returns nil without a manifest' do
      dir = lich
      expect(described_class.check(dir)).to be_nil
      described_class.install(dir, root: payload)
      File.delete(File.join(dir, 'scripts', 'lode/main.rb'))
      File.write(File.join(dir, 'scripts', 'lode/old.rb'), 'edited')
      expect(described_class.check(dir)).to include(version: '1.0.0', missing: ['lode/main.rb'], changed: ['lode/old.rb'])
    end

    it 'does not follow hostile paths while checking' do
      dir = lich
      outside = File.join(@tmp, 'outside-check')
      File.write(outside, 'safe')
      record(dir, { '../outside-check' => Digest::SHA256.hexdigest('safe') })
      expect(described_class.check(dir)).to include(missing: [], changed: [])
      expect(File.read(outside)).to eq('safe')
    end
  end

  describe "command line" do
    def lode(*args, env: {})
      env = { "LICH_DIR" => nil }.merge(env)
      out, err, status = Open3.capture3(env, RbConfig.ruby, File.join(LODE_CODE, "exe", "lode"), *args)
      [out, err, status.exitstatus]
    end

    it "prints usage: exit 0 for no command, 1 for an unknown one" do
      out, err, code = lode
      expect([out, err, code]).to match([/\AUsage: lode/, "", 0])
      expect(lode("fly")).to match([/\AUsage: lode/, "", 1])
    end

    it "installs what the gem carries, names the kept copies, and reports with doctor" do
      dir = lich("Lich With Space")
      out, err, code = lode("install", "--lich-dir", dir)
      expect([err, code]).to eq(["", 0])
      expect(out).to include("installed LODE #{described_class.version}")
      expect(out).not_to include("were kept")
      expect(lode("doctor", "--lich-dir", dir).first).to include("(ok)", "install: LODE #{described_class.version}")

      File.write(File.join(dir, "scripts/lode/main.rb"), "mine")
      expect(lode("doctor", env: { "LICH_DIR" => dir }).first).to include("changed since install: lode/main.rb")
      expect(lode("install", "--lich-dir", dir).first).to include(replaced(dir).first)
    end

    it "warns on a Lich that is too old and still installs" do
      dir = lich("old", version: "5.27.9")
      _, err, code = lode("install", "--lich-dir", dir)
      expect([err, code]).to match([/\Awarning: this Lich is 5.27.9/, 0])
    end

    it "uninstalls, and reports an error as one line with exit 1" do
      dir = lich
      lode("install", "--lich-dir", dir)
      expect(lode("uninstall", "--lich-dir", dir)).to match([/\Aremoved LODE/, "", 0])
      expect(Dir.children(File.join(dir, "scripts"))).to be_empty
      _, err, code = lode("uninstall", "--lich-dir", dir)
      expect([err, code]).to match([/\Alode: [^\n]+\n\z/, 1])
      expect(lode("install", "--lich-dir", @tmp)[1..]).to match([/\Alode: [^\n]+\n\z/, 1])
      expect(lode("install", "--no-such-option")[1..]).to match([/\Alode: [^\n]+\n\z/, 1])
    end

    it "prints the version, the same one the script and its header carry" do
      header = File.read(File.join(LODE_CODE, "scripts", "lode.lic"))[/^\s*Version:\s*(\S+)/, 1]
      expect(lode("version").first).to start_with("lode #{header} ")
    end
  end
end
