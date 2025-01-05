require 'json'
require_relative './decoder'

if ARGV.length < 2
  puts 'Usage: your_bittorrent.sh <command> <args>'
  exit(1)
end

command = ARGV[0]

if command == 'decode'
  # You can use print statements as follows for debugging, they'll be visible when running tests.
  warn 'Logs from your program will appear here'

  # Uncomment this block to pass the first stage
  encoded_str = ARGV[1]
  decoded_str = Decoder.execute(encoded_str)
  puts JSON.generate(decoded_str)
end

if command == 'info'
  path = ARGV[1]
  # TODO: Validation
  torrent_content = Decoder.execute(File.read(path))
  puts "Tracker URL: #{torrent_content[:announce]}"
  puts "Length: #{torrent_content.dig(:info, :length)}"
end
