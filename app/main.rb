require 'json'
require 'digest'
require 'stringio'
require_relative './decoder'
require_relative './encoder'

if ARGV.length < 2
  puts 'Usage: your_bittorrent.sh <command> <args>'
  exit(1)
end

command = ARGV[0]

if command == 'decode'
  # You can use print statements as follows for debugging, they'll be visible when running tests.
  warn 'Logs from your program will appear here'

  encoded_str = ARGV[1]
  decoded_str = Decoder.execute(StringIO.new(encoded_str))
  puts JSON.generate(decoded_str)
end

if command == 'info'
  path = ARGV[1]
  # TODO: Validation
  File.open(path) do |file|
    torrent_content = Decoder.execute(file)
    encoded_info = Encoder.execute(torrent_content[:info])
    info_hash = Digest::SHA1.hexdigest(encoded_info)
    piece_length = torrent_content.dig(:info, :"piece length")
    pieces = torrent_content.dig(:info, :pieces)

    offset = 0
    piece_hashes = []
    while offset < pieces.length
      piece_hashes << pieces[offset...(offset + 20)].unpack('H*')
      offset += 20
    end

    puts "Tracker URL: #{torrent_content[:announce]}"
    puts "Length: #{torrent_content.dig(:info, :length)}"
    puts "Info Hash: #{info_hash}"
    puts "Piece Length: #{piece_length}"
    puts "Piece Hashes: #{piece_hashes.join("\n")}"
  end
end
