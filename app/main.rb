require 'json'
require 'digest'
require 'stringio'
require 'securerandom'
require 'net/http'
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

if command == 'peers'
  path = ARGV[1]
  torrent_meta = File.open(path) { |file| Decoder.execute(file) }

  params = {
    info_hash: Digest::SHA1.digest(Encoder.execute(torrent_meta[:info])),
    peer_id: SecureRandom.bytes(20),
    port: 6881,
    uploaded: 0,
    downloaded: 0,
    left: torrent_meta.dig(:info, :length),
    compact: 1
  }
  uri = URI(torrent_meta[:announce])
  uri.query = URI.encode_www_form(params)

  res_stream = StringIO.new
  Net::HTTP.get_response(uri) { |res| res.read_body(res_stream) }

  res_info = Decoder.execute(res_stream)
  peers = res_info[:peers]
  peer_address = []

  offset = 0
  while offset < peers.length
    ip_address = peers.slice(offset, 4).unpack('C*').join('.')
    port = peers.slice(offset + 4, 2).unpack1('n')
    offset += 6
    peer_address << "#{ip_address}:#{port}"
  end

  puts peer_address.join("\n")
end

if command == 'handshake'
  _, path, peer_address = ARGV
  peer_ip, peer_port = peer_address.split(':')
  torrent_meta = File.open(path) { |file| Decoder.execute(file) }

  handshake = [
    19,
    'BitTorrent protocol'.bytes,
    Array.new(8, 0),
    Digest::SHA1.digest(Encoder.execute(torrent_meta[:info])).bytes,
    SecureRandom.bytes(20).bytes
  ].flatten.pack('C*')

  socket = TCPSocket.new(peer_ip, peer_port.to_i)
  socket.write(handshake)
  res = socket.read(68)
  socket.close

  peer_id = res[48..].unpack1('H*')
  puts "Peer ID: #{peer_id}"
end
