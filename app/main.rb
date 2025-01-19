require 'json'
require 'stringio'
require 'securerandom'
require 'net/http'
require_relative './decoder'
require_relative './torrent_file_info'
require_relative './peer_connection'

DEFAULT_PIECE_BLOCK_SIZE = 16 * 1024

def main
  if ARGV.length < 2
    puts 'Usage: your_bittorrent.sh <command> <args>'
    exit(1)
  end

  command = ARGV[0]

  case command
  when 'decode'
    decode
  when 'info'
    print_info
  when 'peers'
    print_peers
  when 'handshake'
    print_handshake
  when 'download_piece'
    download_piece
  else
    raise NotImplementedError
  end
end

def decode
  decoded_str = Decoder.execute(StringIO.new(ARGV[1]))
  puts JSON.generate(decoded_str)
end

def print_info
  torrent_info = TorrentFileInfo.parse(ARGV[1])
  puts "Tracker URL: #{torrent_info.tracker_url}"
  puts "Length: #{torrent_info.info_length}"
  puts "Info Hash: #{torrent_info.info_hash}"
  puts "Piece Length: #{torrent_info.pieces_length}"
  puts "Piece Hashes: #{torrent_info.piece_hashes.join("\n")}"
end

def print_peers
  torrent_info = TorrentFileInfo.parse(ARGV[1])
  puts query_peers(torrent_info)
    .map { |peer| "#{peer[:ip_address]}:#{peer[:port]}" }
    .join("\n")
end

def print_handshake
  _, path, peer_address = ARGV
  peer_ip, peer_port = peer_address.split(':')
  torrent_info = TorrentFileInfo.parse(path)

  PeerConnection.open(peer_ip, peer_port.to_i, torrent_info) do |conn|
    puts "Peer ID: #{conn.peer_id}"
  end
end

def download_piece
  output_path, torrent_path = ARGV[2..4]
  piece_index = ARGV[4]&.to_i

  torrent_info = TorrentFileInfo.parse(torrent_path)
  expected_hash = torrent_info.piece_hashes[piece_index]

  peers = query_peers(torrent_info)
  peer_ip, peer_port = peers.first.values_at(:ip_address, :port)

  content = ''
  file_bytes_to_read = torrent_info.info_length - piece_index * torrent_info.pieces_length

  PeerConnection.open(peer_ip, peer_port, torrent_info) do |conn|
    raise 'Expected bitfield message' unless conn.read_message[:type] == MessageTypes::BITFIELD

    conn.send_message(MessageTypes::INTERESTED)
    raise 'Expected UNCHOKE message' unless conn.read_message[:type] == MessageTypes::UNCHOKE

    offset = 0
    block_size = [DEFAULT_PIECE_BLOCK_SIZE, file_bytes_to_read].min

    while block_size.positive?
      payload = [piece_index, offset, block_size].flatten.pack('N*')
      conn.send_message(MessageTypes::REQUEST, payload)

      piece_res = conn.read_message
      content << piece_res[:payload][8..]

      offset = content.bytes.length
      block_size = [DEFAULT_PIECE_BLOCK_SIZE,
                    torrent_info.pieces_length - content.bytes.length,
                    file_bytes_to_read - content.bytes.length].min
    end
  end

  raise 'Invalid hash' unless Digest::SHA1.hexdigest(content) == expected_hash

  File.write(output_path, content)
end

def query_peers(torrent_info)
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
  peers_data = res_info[:peers]
  peers = []

  offset = 0
  while offset < peers_data.length
    ip_address = peers_data.slice(offset, 4).unpack('C*').join('.')
    port = peers_data.slice(offset + 4, 2).unpack1('n')
    offset += 6
    peers << { ip_address: ip_address, port: port }
  end

  peers
end

main
