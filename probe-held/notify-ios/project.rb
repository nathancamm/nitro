require "xcodeproj"
project = Xcodeproj::Project.new("NotePct.xcodeproj")
app = project.new_target(:application, "NotePct", :ios, "18.0")
app.add_file_references([project.new_file("App.swift")])
tests = project.new_target(:ui_test_bundle, "NotePctUITests", :ios, "18.0")
tests.add_file_references([project.new_file("Tests.swift")])
tests.add_dependency(app)
[[app, "dev.test.notepct"], [tests, "dev.test.notepct.uitests"]].each do |target, id|
  target.build_configurations.each do |c|
    c.build_settings.merge!("PRODUCT_BUNDLE_IDENTIFIER" => id, "GENERATE_INFOPLIST_FILE" => "YES", "SWIFT_VERSION" => "5.0", "CODE_SIGNING_ALLOWED" => "NO", "TARGETED_DEVICE_FAMILY" => "1", "PRODUCT_NAME" => "$(TARGET_NAME)")
  end
end
tests.build_configurations.each { |c| c.build_settings["TEST_TARGET_NAME"] = "NotePct" }
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, tests)
scheme.save_as(project.path, "NotePct")
