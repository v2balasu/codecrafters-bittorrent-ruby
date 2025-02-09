class MagnetUrlInfo
  attr_reader :tracker_url, :info_hash, :info_digest

  def self.parse_from_link(magnet_link)
    query_params = URI(magnet_link)
                   .query
                   .split('&')
                   .each_with_object({}) do |param, hash|
                     pair = param.split('=')
                     hash[pair.first.to_sym] = URI.decode_www_form_component(pair.last)
                   end

    MagnetUrlInfo.new(query_params[:tr], query_params[:xt]&.split(':')&.last)
  end

  def initialize(tracker_url, info_hash)
    @tracker_url = tracker_url
    @info_hash = info_hash
    @info_digest = [info_hash].pack('H*')
  end
end
