require "mongoid/enum/version"
require "mongoid/enum/validators/multiple_validator"
require "mongoid/enum/configuration"

module Mongoid
  module Enum
    extend ActiveSupport::Concern
    module ClassMethods

      def enum(name, values, options = {})
        field_name = :"#{Mongoid::Enum.configuration.field_name_prefix}#{name}"
        options = default_options(values).merge(options)

        set_values_constant name, values

        create_field field_name, options
        alias_attribute name, field_name

        create_validations field_name, values, options
        define_value_scopes_and_accessors field_name, values, options
      end

      private
      def default_options(values)
        {
          :multiple => false,
          :default  => values.first,
          :required => true,
          :validate => true
        }
      end

      def set_values_constant(name, values)
        const_name = name.to_s.upcase
        const_set const_name, values unless const_defined?(const_name)
      end

      def create_field(field_name, options)
        type = options[:multiple] && Array || Symbol
        field field_name, :type => type, :default => options[:default]
      end

      def create_validations(field_name, values, options)
        if options[:multiple] && options[:validate]
          validates field_name, :'mongoid/enum/validators/multiple' => { :in => values, :allow_nil => !options[:required] }
        elsif options[:validate]
          validates field_name, :inclusion => {:in => values}, :allow_nil => !options[:required]
        end
      end

      def define_value_scopes_and_accessors(field_name, values, options)
        values.each do |value|
          scope value, ->{ where(field_name => value) }

          if options[:multiple]
            define_array_accessor(field_name, value)
          else
            define_string_accessor(field_name, value)
          end
        end
      end

      # MONGOID-8-PREP: switched from `update_attributes!` to `update!` to
      # avoid ActiveModel deprecation warnings on Rails 6.1+ / Mongoid 8.
      #
      # CORRECTION (2026-06-01): an earlier version of this comment claimed
      # `update_attributes!` was REMOVED in Mongoid 8.0 — that was wrong.
      # Per Mongoid 8.0 release notes + Mongoid::Persistable::Updatable API
      # docs, `update_attributes` / `update_attributes!` REMAIN as aliases
      # for `update` / `update!` in Mongoid 8.0.x. They are not removed.
      # They may emit ActiveModel deprecation warnings (Rails 6.1+).
      #
      # The migration from `update_attributes!` to `update!` in this gem
      # is therefore a deprecation-cleanup, not a hard-breakage fix. The
      # gem works either way on Mongoid 8.0. Keeping `update!` here for
      # forward-compat with Mongoid 9.x (where the aliases may be
      # removed) and to silence the warning.
      #
      # This change was paired with the fifgc Rails 7.0 → 7.1 migration
      # which forced Mongoid 7.4 → 8.0+ (mongoid 7 caps activemodel < 7.1).
      def define_array_accessor(field_name, value)
        class_eval "def #{value}?() self.#{field_name}.include?(:#{value}) end"
        class_eval "def #{value}!() update! :#{field_name} => (self.#{field_name} || []) + [:#{value}] end"
      end

      def define_string_accessor(field_name, value)
        class_eval "def #{value}?() self.#{field_name} == :#{value} end"
        class_eval "def #{value}!() update! :#{field_name} => :#{value} end"
      end
    end
  end
end
