# Generates a spoken version of each draft with GeneratorKit (Kokoro).
#
#   bundle exec ruby scripts/draft-audio.rb            # one pass over _drafts
#   bundle exec ruby scripts/draft-audio.rb --watch    # keep regenerating on change
#   bundle exec ruby scripts/draft-audio.rb --print    # show the newest draft's spoken text
#
# Audio lands in assets/audio/drafts/<draft-name>.wav (gitignored); the post
# layout shows a player for it when previewing with --drafts.

require "date"
require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require "yaml"
require "kramdown"
require "kramdown-parser-gfm"

ROOT = File.expand_path("..", __dir__)
DRAFTS = File.join(ROOT, "_drafts")
OUT = File.join(ROOT, "assets", "audio", "drafts")
VOICE = ENV.fetch("DRAFT_AUDIO_VOICE", "kokoro-am-adam")
GK = ENV.fetch("GENERATOR_KIT",
               File.expand_path("~/PARALocal/apps/GeneratorKit/Scripts/generator-kit"))
SETTLE_SECONDS = 3
FAILED = {}

def log(msg)
  puts "[draft-audio] #{msg}"
  $stdout.flush
end

SKIP = %i[img codeblock codespan math comment xml_comment xml_pi].freeze
BLOCKS = %i[p header li blockquote dt dd tr].freeze

HTML_SKIP = %w[script style figure figcaption video audio iframe img].freeze
HTML_BLOCKS = %w[p div section h1 h2 h3 h4 h5 h6 li blockquote].freeze
QUOTES = { lsquo: "‘", rsquo: "’", ldquo: "“", rdquo: "”" }.freeze

def speakable(el, out)
  return if SKIP.include?(el.type)

  if el.type == :html_element
    return if HTML_SKIP.include?(el.value)
    # Photo captions describe images a listener can't see.
    return if el.attr["class"].to_s.split.include?("post-photo-caption")
  end

  case el.type
  when :text then out << el.value
  when :smart_quote then out << QUOTES.fetch(el.value, "'")
  when :typographic_sym then out << { mdash: " — ", ndash: " – ", hellip: "…" }.fetch(el.value, " ")
  when :entity then out << el.value.char
  when :br then out << " "
  end
  el.children.each { |c| speakable(c, out) }
  out << "." if el.type == :header && out !~ /[.!?:…]\s*\z/
  out << "\n\n" if BLOCKS.include?(el.type) || (el.type == :html_element && HTML_BLOCKS.include?(el.value))
end

def speech_text(path)
  raw = File.read(path, encoding: "UTF-8")
  front = {}
  if raw =~ /\A---\s*\n(.*?)\n---\s*\n/m
    front = YAML.safe_load(Regexp.last_match(1), permitted_classes: [Date, Time]) || {}
    raw = Regexp.last_match.post_match
  end
  out = +""
  speakable(Kramdown::Document.new(raw, input: "GFM").root, out)
  body = out.gsub(/[ \t]+/, " ").gsub(/ *\n */, "\n").gsub(/\n{3,}/, "\n\n").strip
  title = front["title"].to_s.strip
  [title, body].reject(&:empty?).join(".\n\n")
end

def generate(draft)
  name = File.basename(draft, ".md")
  text = speech_text(draft)
  return if text.empty?

  digest = Digest::SHA256.hexdigest("#{VOICE}\n#{text}")
  audio = File.join(OUT, "#{name}.wav")
  stamp = File.join(OUT, "#{name}.sha256")
  return if File.exist?(audio) && File.exist?(stamp) && File.read(stamp).strip == digest
  return if FAILED[name] == digest # retry only after the text changes

  FAILED[name] = digest
  FileUtils.mkdir_p(OUT)
  FileUtils.rm_f([audio, stamp]) # the player shows "generating…" instead of stale audio
  log "speaking #{name} (#{text.split.size} words, #{VOICE})…"

  Dir.mktmpdir("draft-audio") do |tmp|
    input = File.join(tmp, "input.txt")
    File.write(input, text)
    stdout, stderr, status = Open3.capture3(GK, "generate", "--text-file", input,
                                            "--language", "en", "--voice", VOICE,
                                            "--output-root", tmp, chdir: tmp)
    unless status.success?
      log "GeneratorKit failed for #{name}: #{stderr.strip}"
      return
    end
    # WAV, not AAC: VS Code's built-in browser can't decode AAC.
    FileUtils.mv(JSON.parse(stdout).fetch("path"), audio)
    File.write(stamp, digest)
    FAILED.delete(name)
    log "ready assets/audio/drafts/#{name}.wav"
  end
rescue StandardError => e
  log "error for #{File.basename(draft)}: #{e.message}"
end

def drafts_newest_first
  Dir[File.join(DRAFTS, "*.md")].sort_by { |f| -File.mtime(f).to_f }
end

if ARGV.include?("--print")
  drafts_newest_first.first(1).each { |d| puts speech_text(d) }
  exit 0
end

unless File.executable?(GK)
  log "GeneratorKit CLI not found at #{GK} — skipping spoken drafts (set GENERATOR_KIT)."
  exit 0
end

watch = ARGV.include?("--watch")
parent = ENV["DRAFT_AUDIO_PARENT_PID"]&.to_i

loop do
  drafts_newest_first.each do |draft|
    # Wait until the file stops changing so half-typed edits aren't spoken.
    next if watch && Time.now - File.mtime(draft) < SETTLE_SECONDS

    generate(draft)
  end
  break unless watch

  if parent
    begin
      Process.kill(0, parent)
    rescue Errno::ESRCH
      break
    end
  end
  sleep 2
end
