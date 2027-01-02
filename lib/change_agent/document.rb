# frozen_string_literal: true

module ChangeAgent
  class Document
    attr_writer :contents
    attr_accessor :path
    alias key path

    def initialize(path, client_or_directory = nil)
      @path = path
      @client = if client_or_directory.instance_of?(ChangeAgent::Client)
                  client_or_directory
                else
                  ChangeAgent::Client.new(client_or_directory)
                end
    end

    def repo
      @client.repo
    end

    def contents
      @contents ||= blob_contents
    end

    def changed?
      contents != blob_contents
    end

    def save
      oid = repo.write contents, :blob
      create_commit("Updating #{path}") { |index| index.add(path: path, oid: oid, mode: 0o100644) }
    end
    alias write save

    def delete(file = path)
      return false if repo.head_unborn?

      create_commit("Removing #{path}") { |index| index.remove(file) }
    rescue Rugged::IndexError
      false
    end

    def inspect
      "#<ChangeAgent::Document path=\"#{path}\">"
    end

    private

    # Build each commit from the tree of its parent. `repo.index` is never written
    # back to disk, so it can be missing keys saved elsewhere or merged by a pull
    def create_commit(message)
      head = repo.head.target unless repo.empty?
      index = Rugged::Index.new
      index.read_tree(head.tree) if head
      yield index

      Rugged::Commit.create repo,
                            message: message,
                            parents: [head].compact,
                            tree: index.write_tree(repo),
                            update_ref: 'HEAD'
    end

    def blob_contents
      tree = repo.head.target.tree
      blob = repo.lookup tree.path(path)[:oid]
      blob.content.force_encoding('UTF-8')
    rescue Rugged::ReferenceError, Rugged::TreeError
      nil
    end
  end
end
