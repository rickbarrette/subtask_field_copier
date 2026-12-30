#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../test_helper', __dir__)

class SubtaskFieldCopierTest < Redmine::IntegrationTest
  def setup
    @saved_fields = SubtaskFieldCopier.registered_fields
    SubtaskFieldCopier.registered_fields = []
    @key = field('Key tag')
    @bay = field('Bay', default_value: 'Any')
    @parent = Issue.generate!(project_id: 1, tracker_id: 1, custom_field_values: { @key.id.to_s => '42', @bay.id.to_s => 'Two' })
    log_user('jsmith', 'jsmith')
  end

  def teardown
    SubtaskFieldCopier.registered_fields = @saved_fields
  end

  def field(name, attributes = {})
    IssueCustomField.create!({ name: name, field_format: 'string', is_for_all: true, trackers: Tracker.all }.merge(attributes))
  end

  def assert_form_value(expected, custom_field)
    assert_select "input[name='issue[custom_field_values][#{custom_field.id}]']" do |inputs|
      assert_equal expected, inputs.first['value'].to_s
    end
  end

  def test_the_new_subtask_page_has_the_parents_values
    get '/projects/ecookbook/issues/new', params: { issue: { parent_issue_id: @parent.id, tracker_id: 1 } }
    assert_response :success
    assert_form_value '42', @key
    # Still at its default, so the parent's replaces it
    assert_form_value 'Two', @bay
  end

  def test_a_new_issue_without_a_parent
    get '/projects/ecookbook/issues/new', params: { issue: { tracker_id: 1 } }
    assert_form_value '', @key
    assert_form_value 'Any', @bay
  end

  def test_what_was_typed_is_kept
    post '/projects/ecookbook/issues',
         params: { issue: { parent_issue_id: @parent.id, tracker_id: 1, subject: 'Sub', custom_field_values: { @key.id.to_s => '' } } }
    subtask = Issue.last
    assert_equal @parent, subtask.parent
    assert_equal '', subtask.custom_field_value(@key).to_s
    assert_equal 'Two', subtask.custom_field_value(@bay)
  end

  def test_a_parent_they_cannot_see
    @parent.update_columns(is_private: true, author_id: 1, assigned_to_id: nil)
    Role.where(issues_visibility: 'all').update_all(issues_visibility: 'default')
    get '/projects/ecookbook/issues/new', params: { issue: { parent_issue_id: @parent.id, tracker_id: 1 } }
    assert_form_value '', @key
  end

  def test_a_field_hidden_from_their_role
    @key.update!(visible: false, role_ids: [3])
    issue = Issue.new(project_id: 1, tracker_id: 1, author: User.find(2))
    SubtaskFieldCopier.copy_from_parent(issue, @parent.reload, User.find(2))
    assert_equal '', issue.custom_field_value(@key).to_s
    assert_equal 'Two', issue.custom_field_value(@bay)
  end

  def test_fields_other_plugins_register
    SubtaskFieldCopier.registered_fields = [:category, :no_such_field]
    @parent.update!(category_id: 1)
    issue = Issue.new(project_id: 1, tracker_id: 1)
    SubtaskFieldCopier.copy_from_parent(issue, @parent, User.find(2))
    assert_equal 1, issue.category_id
    issue = Issue.new(project_id: 1, tracker_id: 1)
    SubtaskFieldCopier.copy_from_parent(issue, @parent, User.find(2), 'category_id' => '')
    assert_nil issue.category_id
  end
end
