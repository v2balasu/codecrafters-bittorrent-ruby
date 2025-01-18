require 'json'
require 'digest'
require 'stringio'
require 'securerandom'
require 'net/http'
require_relative './decoder'
require_relative './encoder'

TorrentInfo = Struct.new(:metadata, :tracker_url, :info_length, :info_hash, :info_digest, :pieces_length, :piece_hashes)

def main
  if ARGV.length < 2
    puts 'Usage: your_bittorrent.sh <command> <args>'
    exit(1)
  end

  command = ARGV[0]
  decode(ARGV[1]) if command == 'decode'

  torrent_info = parse_torrent_info(ARGV[1])

  case command
  when 'info'
    print_info(torrent_info)
  when 'peers'
    print_peers(torrent_info)
  when 'handshake'
    print_handshake(torrent_info)
  else
    raise NotImplementedError
  end
end

def decode(encoded_str)
  decoded_str = Decoder.execute(StringIO.new(encoded_str))
  puts JSON.generate(decoded_str)
end

def print_info(torrent_info)
  puts "Tracker URL: #{torrent_info.tracker_url}"
  puts "Length: #{torrent_info.info_length}"
  puts "Info Hash: #{torrent_info.info_hash}"
  puts "Piece Length: #{torrent_info.pieces_length}"
  puts "Piece Hashes: #{torrent_info.piece_hashes.join("\n")}"
end

def print_peers(torrent_info)
  params = {
    info_hash: torrent_info.info_digest,
    peer_id: SecureRandom.bytes(20),
    port: 6881,
    uploaded: 0,
    downloaded: 0,
    left: torrent_info.info_length,
    compact: 1
  }

  uri = URI(torrent_info.tracker_url)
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

def print_handshake(torrent_info)
  _, _path, peer_address = ARGV
  peer_ip, peer_port = peer_address.split(':')

  handshake = [
    19,
    'BitTorrent protocol'.bytes,
    Array.new(8, 0),
    torrent_info.info_digest.bytes,
    SecureRandom.bytes(20).bytes
  ].flatten.pack('C*')

  socket = TCPSocket.new(peer_ip, peer_port.to_i)
  socket.write(handshake)
  res = socket.read(68)
  socket.close

  peer_id = res[48..].unpack1('H*')
  puts "Peer ID: #{peer_id}"
end

def parse_torrent_info(path)
  metadata = File.open(path) { |file| Decoder.execute(file) }

  encoded_info = Encoder.execute(metadata[:info])
  info_hash = Digest::SHA1.hexdigest(encoded_info)
  info_digest = Digest::SHA1.digest(encoded_info)
  piece_length = metadata.dig(:info, :"piece length")
  pieces = metadata.dig(:info, :pieces)

  offset = 0
  piece_hashes = []
  while offset < pieces.length
    piece_hashes << pieces[offset...(offset + 20)].unpack('H*')
    offset += 20
  end

  TorrentInfo.new(
    metadata,
    metadata[:announce],
    metadata.dig(:info, :length),
    info_hash,
    info_digest,
    piece_length,
    piece_hashes
  )
end

main
