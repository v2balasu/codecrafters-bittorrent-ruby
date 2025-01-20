class Downloader
  def download_full(output_path, peer_addresses, torrent_info)
    pool = DownloadPool.new(peer_addresses, torrent_info, output_path)
    pool.run
  end

  def self.download_piece(peer_connection, piece_index, torrent_info)
    raise 'Expected BITFIELD message' unless peer_connection.read_message[:type] == MessageTypes::BITFIELD

    peer_connection.send_message(MessageTypes::INTERESTED)

    raise 'Expected UNCHOKE message' unless peer_connection.read_message[:type] == MessageTypes::UNCHOKE

    expected_hash = torrent_info.piece_hashes[piece_index]
    remaining_file_length = torrent_info.info_length - piece_index * torrent_info.pieces_length
    remaining_piece_length = torrent_info.pieces_length
    downloaded_content = ''

    loop do
      block_size = [DEFAULT_PIECE_BLOCK_SIZE, remaining_file_length, remaining_piece_length].min
      break unless block_size.positive?

      payload = [piece_index, downloaded_content.size, block_size].flatten.pack('N*')
      peer_connection.send_message(MessageTypes::REQUEST, payload)

      piece_res = peer_connection.read_message
      block_content = piece_res[:payload][8..]
      downloaded_content << block_content

      remaining_file_length -= block_content.bytes.length
      remaining_piece_length -= block_content.bytes.length
    end

    peer_connection.send_message(MessageTypes::CANCEL)
    file_hash = Digest::SHA1.hexdigest(downloaded_content)
    unless file_hash == expected_hash
      raise "Invalid Piece Hash expected #{expected_hash} got #{file_hash} idx #{piece_index}"
    end

    downloaded_content
  end
end

class DownloadPool
  def initialize(peer_addresses, torrent_info, output_path)
    @work_queue = Queue.new
    @downloaded_pieces = {}
    @peer_addresses = peer_addresses
    @torrent_info = torrent_info
    @output_path = output_path
  end

  def run
    queue_work
    @peer_addresses.map { |pa| create_worker(pa, @torrent_info) }.each(&:join)

    output_file = File.open(@output_path, 'w')

    @torrent_info.piece_hashes.each do |hash|
      piece = @downloaded_pieces[hash]
      raise 'PIECE NOT FOUND' unless piece

      output_file.write(piece)
    end

    output_file.close
  end

  def queue_work
    @torrent_info.piece_hashes.each_with_index do |hash, idx|
      proc = proc do |conn|
        @downloaded_pieces[hash] = Downloader.download_piece(conn, idx, @torrent_info)
      end

      @work_queue.enq(proc)
    end

    @peer_addresses.count.times { @work_queue.enq('done') }
  end

  def create_worker(peer_address, torrent_info)
    Thread.new(@work_queue) do |queue|
      loop do
        func = queue.pop
        next unless func

        break if func == 'done'

        PeerConnection.open(peer_address[:ip_address], peer_address[:port], torrent_info) { |conn| func.call(conn) }
      end
    end
  end
end
