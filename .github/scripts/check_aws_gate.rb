# Offline check. Read job conditions without credentials or workflow execution.
require "yaml"

gate = "vars.AWS_DEPLOYMENT_ENABLED == 'true'"
errors = []
protected_jobs = []
Dir.glob(File.expand_path("../workflows/*.{yml,yaml}", __dir__)).sort.each do |file|
  workflow = YAML.safe_load(File.read(file))
  jobs = workflow.fetch("jobs")
  aws = jobs.select do |_, job|
    job.fetch("steps", []).any? { |step| step["uses"].to_s.start_with?("aws-actions/") ||
      step["run"].to_s.match?(/\baws\s+(eks|ecr|sts|s3|iam|kafka|guardduty)\b/) }
  end
  jobs.each do |name, job|
    id = "#{File.basename(file)}/#{name}"
    condition = job.fetch("if", "").to_s.strip
    if aws.key?(name) || (!aws.empty? && id != "docker.yml/build-test")
      protected_jobs << id
      unless (condition == gate || condition.start_with?(gate + " && ")) && !condition.include?("||")
        errors << "#{id} must require the AWS opt-in at job level"
      end
    elsif condition.include?("AWS_DEPLOYMENT_ENABLED")
      errors << "#{id} must remain available without AWS"
    end
  end
end
abort "No AWS jobs found" if protected_jobs.empty?
abort errors.join("\n") unless errors.empty?
puts "Verified the default-off gate on #{protected_jobs.length} AWS workflow jobs"
